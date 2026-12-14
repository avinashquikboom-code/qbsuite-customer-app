import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import '../network/api_client.dart';
import '../network/app_url.dart';
import '../utils/payment_platform.dart';

/// Reading this provider starts the app-wide StoreKit transaction observer
/// (iOS only, idempotent). `MyApp` reads it at startup so transactions that
/// finish outside an active purchase (Ask to Buy approvals, interrupted
/// purchases) are picked up and finished.
final appleIapServiceProvider = Provider<AppleIapService>((ref) {
  final service = AppleIapService(ApiClient().dio);
  service.startTransactionObserver();
  ref.onDispose(service.dispose);
  return service;
});

enum AppleIapStatus {
  pending,
  processing,
  success,
  failed,
  cancelled,
}

class AppleIapResult {
  final AppleIapStatus status;
  final String? transactionId;
  final String? productId;
  final String? receiptNumber;
  final String? message;
  final double? amount;
  final DateTime? timestamp;
  final Map<String, dynamic>? backendData;

  const AppleIapResult({
    required this.status,
    this.transactionId,
    this.productId,
    this.receiptNumber,
    this.message,
    this.amount,
    this.timestamp,
    this.backendData,
  });

  bool get isSuccess => status == AppleIapStatus.success;
}

enum AppleIapRestoreStatus { restored, nothingToRestore, failed }

/// Outcome of [AppleIapService.restorePurchases].
class AppleIapRestoreResult {
  final AppleIapRestoreStatus status;

  /// Subscriptions the backend verified (and that were finished in StoreKit).
  final int restoredCount;

  /// Restored items the backend rejected or could not be reached for. They are
  /// left unfinished in StoreKit so they are retried later.
  final int failedCount;
  final String message;

  const AppleIapRestoreResult({
    required this.status,
    required this.message,
    this.restoredCount = 0,
    this.failedCount = 0,
  });

  bool get hasRestored => status == AppleIapRestoreStatus.restored;
}

/// One foreground flow (a purchase or a restore) that temporarily owns the
/// transactions it is waiting for. See [AppleIapService._onPurchaseUpdates].
class _ForegroundSession {
  _ForegroundSession({
    required this.claims,
    required this.handle,
    this.onStreamError,
  });

  /// Whether this session wants [purchase] instead of the background observer.
  final bool Function(PurchaseDetails purchase) claims;
  final void Function(PurchaseDetails purchase) handle;
  final void Function(Object error)? onStreamError;
}

class AppleIapService {
  AppleIapService(
    this._dio, {
    InAppPurchase? iap,
    Duration restoreSettleDelay = const Duration(milliseconds: 1500),
  }) : _iapOverride = iap,
       _restoreSettleDelay = restoreSettleDelay;

  final Dio _dio;
  final InAppPurchase? _iapOverride;

  /// StoreKit 1 can deliver restored transactions slightly after the restore
  /// future completes (it fetches the receipt first), so [restorePurchases]
  /// waits this long for stragglers before totalling the result.
  final Duration _restoreSettleDelay;

  InAppPurchase get _iap => _iapOverride ?? InAppPurchase.instance;

  static const String defaultBundleId = 'com.qbsuite.qbCustomer';
  static const String _creditPackMarker = '.aicredits.';

  /// True while a purchase or a restore started from the UI is running.
  bool _isPurchaseInProgress = false;

  // --- App-wide transaction observer state ---------------------------------
  //
  // `purchaseStream` is only ever subscribed to ONCE, here. Foreground flows
  // (purchaseProduct / restorePurchases) do not subscribe themselves; they
  // register a [_ForegroundSession] and the single listener routes each
  // transaction either to that session or to the background handler. Because
  // exactly one component sees each delivery, the two can never both process
  // (and both finish) the same transaction.
  StreamSubscription<List<PurchaseDetails>>? _observerSub;
  _ForegroundSession? _foreground;

  /// Backend verification needs a signed-in customer. Until then, background
  /// transactions are parked in [_deferred] and retried when a session starts.
  bool _customerSessionActive = false;
  final Map<String, PurchaseDetails> _deferred = {};

  /// Verify+finish work currently running, keyed by transaction. A second
  /// delivery of the same transaction joins the running work instead of
  /// starting its own.
  final Map<String, Future<Map<String, dynamic>>> _inFlight = {};

  /// Transactions already finished in StoreKit during this app run, so
  /// `completePurchase` is never called twice for one transaction.
  final Set<String> _finishedKeys = {};

  static String planProductId(String planCodeOrId, String billingCycle) {
    final slug = planCodeOrId
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    final cycle = billingCycle.toUpperCase() == 'YEARLY' ? 'yearly' : 'monthly';
    return '$defaultBundleId.plan.$slug.$cycle';
  }

  static String creditPackProductId(int credits) {
    return '$defaultBundleId.aicredits.$credits';
  }

  /// AI credit packs are consumables: StoreKit never restores them.
  static bool isConsumableProductId(String productId) =>
      productId.contains(_creditPackMarker);

  /// Billing cycle encoded in a plan product ID (`...<plan>.yearly|monthly`).
  static String billingCycleFromProductId(String productId) =>
      productId.toLowerCase().endsWith('.yearly') ? 'YEARLY' : 'MONTHLY';

  /// Credit count encoded in a credit pack product ID (`...aicredits.<n>`).
  static int? creditsFromProductId(String productId) {
    if (!isConsumableProductId(productId)) return null;
    return int.tryParse(productId.split('.').last);
  }

  /// Fetches server-defined App Store product mappings when available.
  Future<Map<String, dynamic>> fetchProductCatalog() async {
    try {
      final response = await _dio.get(AppUrl.appleIapProducts);
      if (response.data is Map<String, dynamic>) {
        final data = response.data['data'];
        if (data is Map<String, dynamic>) return data;
      }
    } catch (e) {
      debugPrint('[APPLE_IAP_CATALOG_WARN] $e');
    }
    return const {};
  }

  // ---------------------------------------------------------------------------
  // App-wide transaction observer
  // ---------------------------------------------------------------------------

  /// Starts the single long-lived listener on `purchaseStream`. Safe to call
  /// repeatedly; does nothing off iOS.
  void startTransactionObserver() {
    if (!PaymentPlatform.isIOS || _observerSub != null) return;
    try {
      _observerSub = _iap.purchaseStream.listen(
        _onPurchaseUpdates,
        onError: (Object err) {
          debugPrint('[APPLE_IAP_OBSERVER_ERROR] $err');
          _foreground?.onStreamError?.call(err);
        },
      );
    } catch (e) {
      debugPrint('[APPLE_IAP_OBSERVER_WARN] could not listen: $e');
    }
  }

  /// Stops the observer. Called when the provider is disposed.
  void dispose() {
    final sub = _observerSub;
    _observerSub = null;
    if (sub != null) unawaited(sub.cancel());
    _foreground = null;
    _deferred.clear();
  }

  /// The app tells the service whether a customer is signed in. Transactions
  /// that arrived while nobody was signed in (typically unfinished ones that
  /// StoreKit redelivers at launch) are verified as soon as a session starts.
  void setCustomerSessionActive(bool active) {
    final becameActive = active && !_customerSessionActive;
    _customerSessionActive = active;
    if (becameActive) unawaited(retryPendingTransactions());
  }

  /// Re-attempts transactions parked because there was no session or the
  /// backend could not verify them. Failures are parked again.
  Future<void> retryPendingTransactions() async {
    if (!_customerSessionActive || _deferred.isEmpty) return;
    final parked = _deferred.values.toList();
    _deferred.clear();
    for (final purchase in parked) {
      await _handleInBackground(purchase);
    }
  }

  /// The ONLY consumer of `purchaseStream`. Routes every delivery to the
  /// foreground session that claims it, otherwise to the background handler.
  void _onPurchaseUpdates(List<PurchaseDetails> purchases) {
    for (final purchase in purchases) {
      final session = _foreground;
      if (session != null && session.claims(purchase)) {
        session.handle(purchase);
      } else {
        unawaited(_handleInBackground(purchase));
      }
    }
  }

  /// Handles a transaction no UI flow is waiting for: Ask to Buy approvals,
  /// purchases interrupted by an app kill, redeliveries at launch.
  Future<void> _handleInBackground(PurchaseDetails purchase) async {
    try {
      switch (purchase.status) {
        case PurchaseStatus.pending:
          // Awaiting approval (Ask to Buy). A `purchased` update follows.
          return;
        case PurchaseStatus.canceled:
        case PurchaseStatus.error:
          if (purchase.pendingCompletePurchase) {
            await _iap.completePurchase(purchase);
          }
          return;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          break;
      }

      final key = _transactionKey(purchase);
      if (_finishedKeys.contains(key)) return;

      if (!_customerSessionActive) {
        _deferred[key] = purchase;
        return;
      }

      final productId = purchase.productID;
      final isCredits = isConsumableProductId(productId);
      // The backend resolves the plan from the product ID when planId is
      // omitted, so product ID, type and cycle/credits are all it needs.
      await _verifyAndComplete(
        purchase,
        purchaseType: isCredits ? 'AI_CREDITS' : 'SUBSCRIPTION',
        billingCycle: billingCycleFromProductId(productId),
        credits: creditsFromProductId(productId),
      );
      _deferred.remove(key);
    } catch (e) {
      // Not finished in StoreKit, so it is redelivered on the next launch;
      // keep it so a new session (or the next retry) can try again.
      debugPrint('[APPLE_IAP_BACKGROUND_WARN] ${purchase.productID}: $e');
      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        _deferred[_transactionKey(purchase)] = purchase;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Verify + finish (shared by every path)
  // ---------------------------------------------------------------------------

  static String _transactionKey(PurchaseDetails purchase) =>
      purchase.purchaseID ??
      '${purchase.productID}@${purchase.transactionDate ?? ''}';

  /// Verifies [purchase] with the backend and, only if the backend accepts it,
  /// finishes it in StoreKit. Throws when verification fails (the transaction
  /// stays unfinished). Concurrent calls for the same transaction share one run.
  Future<Map<String, dynamic>> _verifyAndComplete(
    PurchaseDetails purchase, {
    required String purchaseType,
    dynamic planId,
    required String billingCycle,
    int? credits,
    String? activationDate,
  }) {
    final key = _transactionKey(purchase);
    final running = _inFlight[key];
    if (running != null) return running;

    final work = () async {
      final verified = await _verifyOnBackend(
        purchase: purchase,
        purchaseType: purchaseType,
        planId: planId,
        billingCycle: billingCycle,
        credits: credits,
        activationDate: activationDate,
      );

      // Only finish the StoreKit transaction after backend verification
      // succeeds. StoreKit 2 reports restored entitlements as not "pending
      // complete", but finishing them is harmless, so restored ones are
      // finished too.
      final shouldFinish =
          purchase.purchaseID != null &&
          (purchase.pendingCompletePurchase ||
              purchase.status == PurchaseStatus.restored);
      if (shouldFinish && !_finishedKeys.contains(key)) {
        await _iap.completePurchase(purchase);
        _finishedKeys.add(key);
      }
      return verified;
    }().whenComplete(() {
      // Block body on purpose: an arrow body would return the stored future
      // itself and make this future wait on its own completion (a deadlock).
      _inFlight.remove(key);
    });

    _inFlight[key] = work;
    return work;
  }

  // ---------------------------------------------------------------------------
  // Purchase
  // ---------------------------------------------------------------------------

  /// Initiates a StoreKit 2 purchase on iOS and verifies the signed transaction on the backend.
  Future<AppleIapResult> purchaseProduct({
    required String productId,
    required String purchaseType, // 'SUBSCRIPTION' or 'AI_CREDITS'
    dynamic planId,
    String billingCycle = 'MONTHLY',
    int? credits,
    String? activationDate,
    void Function(AppleIapStatus status, String message)? onStateChanged,
  }) async {
    if (!PaymentPlatform.isIOS) {
      return const AppleIapResult(
        status: AppleIapStatus.failed,
        message: 'Apple In-App Purchase is only supported on iOS devices.',
      );
    }

    if (_isPurchaseInProgress) {
      return const AppleIapResult(
        status: AppleIapStatus.failed,
        message: 'A payment is already in progress. Please wait.',
      );
    }

    _isPurchaseInProgress = true;
    final completer = Completer<AppleIapResult>();

    try {
      final iap = _iap;
      final available = await iap.isAvailable();
      if (!available) {
        return const AppleIapResult(
          status: AppleIapStatus.failed,
          message: 'App Store purchases are unavailable on this device.',
        );
      }

      onStateChanged?.call(
        AppleIapStatus.processing,
        'Loading App Store product details...',
      );

      final response = await iap.queryProductDetails({productId});
      if (response.error != null) {
        return AppleIapResult(
          status: AppleIapStatus.failed,
          productId: productId,
          message: response.error!.message,
        );
      }

      if (response.productDetails.isEmpty) {
        return AppleIapResult(
          status: AppleIapStatus.failed,
          productId: productId,
          message:
              'Product "$productId" is not configured in App Store Connect.',
        );
      }

      final product = response.productDetails.first;

      // Make sure the shared listener exists (normally started at app launch).
      startTransactionObserver();

      Future<void> handlePurchase(PurchaseDetails purchase) async {
        try {
          if (purchase.status == PurchaseStatus.pending) {
            onStateChanged?.call(
              AppleIapStatus.pending,
              'Awaiting App Store approval...',
            );
            return;
          }

          if (purchase.status == PurchaseStatus.canceled) {
            if (purchase.pendingCompletePurchase) {
              await iap.completePurchase(purchase);
            }
            if (!completer.isCompleted) {
              completer.complete(
                AppleIapResult(
                  status: AppleIapStatus.cancelled,
                  productId: productId,
                  message: 'Purchase was cancelled.',
                ),
              );
            }
            return;
          }

          if (purchase.status == PurchaseStatus.error) {
            if (purchase.pendingCompletePurchase) {
              await iap.completePurchase(purchase);
            }
            if (!completer.isCompleted) {
              completer.complete(
                AppleIapResult(
                  status: AppleIapStatus.failed,
                  productId: productId,
                  message:
                      purchase.error?.message ??
                      'App Store payment failed. Please try again.',
                ),
              );
            }
            return;
          }

          if (purchase.status == PurchaseStatus.purchased ||
              purchase.status == PurchaseStatus.restored) {
            onStateChanged?.call(
              AppleIapStatus.processing,
              'Verifying purchase securely with server...',
            );

            try {
              // Verifies, then finishes the transaction only on success.
              final verified = await _verifyAndComplete(
                purchase,
                purchaseType: purchaseType,
                planId: planId,
                billingCycle: billingCycle,
                credits: credits,
                activationDate: activationDate,
              );

              if (!completer.isCompleted) {
                completer.complete(
                  AppleIapResult(
                    status: AppleIapStatus.success,
                    transactionId:
                        verified['transactionId']?.toString() ??
                        purchase.purchaseID,
                    productId: productId,
                    receiptNumber: verified['receiptNumber']?.toString(),
                    amount: product.rawPrice,
                    timestamp: DateTime.now(),
                    message: 'Payment verified and activated.',
                    backendData: verified,
                  ),
                );
              }
            } catch (err) {
              if (!completer.isCompleted) {
                completer.complete(
                  AppleIapResult(
                    status: AppleIapStatus.failed,
                    productId: productId,
                    transactionId: purchase.purchaseID,
                    message:
                        'Server verification failed: ${err.toString().replaceFirst('Exception: ', '')}',
                  ),
                );
              }
            }
          }
        } catch (err) {
          if (!completer.isCompleted) {
            completer.complete(
              AppleIapResult(
                status: AppleIapStatus.failed,
                productId: productId,
                message: 'App Store payment failed: $err',
              ),
            );
          }
        }
      }

      // While this purchase runs it owns transactions for its product; the
      // shared listener hands those to us and everything else to the
      // background handler.
      _foreground = _ForegroundSession(
        claims: (purchase) => purchase.productID == productId,
        handle: (purchase) => unawaited(handlePurchase(purchase)),
        onStreamError: (err) {
          if (!completer.isCompleted) {
            completer.complete(
              AppleIapResult(
                status: AppleIapStatus.failed,
                productId: productId,
                message: 'App Store stream error: $err',
              ),
            );
          }
        },
      );

      final purchaseParam = PurchaseParam(productDetails: product);
      final started = purchaseType == 'AI_CREDITS'
          ? await iap.buyConsumable(purchaseParam: purchaseParam)
          : await iap.buyNonConsumable(purchaseParam: purchaseParam);

      if (!started && !completer.isCompleted) {
        completer.complete(
          AppleIapResult(
            status: AppleIapStatus.failed,
            productId: productId,
            message: 'Unable to initiate App Store checkout.',
          ),
        );
      }

      return await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => AppleIapResult(
          status: AppleIapStatus.pending,
          productId: productId,
          message:
              'Payment confirmation timed out. If charged, use Restore Purchases or check Payment History.',
        ),
      );
    } catch (e) {
      return AppleIapResult(
        status: AppleIapStatus.failed,
        productId: productId,
        message: 'Payment initialization error: $e',
      );
    } finally {
      // Hand transactions back to the background handler and never leave the
      // in-progress guard stuck, whatever happened above.
      _foreground = null;
      _isPurchaseInProgress = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Restore
  // ---------------------------------------------------------------------------

  /// Restores previous subscription purchases (App Store requirement).
  ///
  /// Each restored item is verified with the backend (`purchaseType:
  /// SUBSCRIPTION`; the backend resolves the plan from the product ID) and
  /// only finished in StoreKit after the backend accepts it. Consumable AI
  /// credit packs are skipped.
  Future<AppleIapRestoreResult> restorePurchases() async {
    if (!PaymentPlatform.isIOS) {
      return const AppleIapRestoreResult(
        status: AppleIapRestoreStatus.failed,
        message: 'Restore Purchases is only available on iOS devices.',
      );
    }

    // Shares the guard with purchaseProduct so the two never run together.
    if (_isPurchaseInProgress) {
      return const AppleIapRestoreResult(
        status: AppleIapRestoreStatus.failed,
        message: 'A payment is already in progress. Please wait.',
      );
    }

    _isPurchaseInProgress = true;
    final tasks = <Future<void>>[];
    var restored = 0;
    var failed = 0;
    String? lastError;

    Future<void> restoreOne(PurchaseDetails purchase) async {
      if (isConsumableProductId(purchase.productID)) return;
      try {
        await _verifyAndComplete(
          purchase,
          purchaseType: 'SUBSCRIPTION',
          billingCycle: billingCycleFromProductId(purchase.productID),
        );
        restored++;
      } catch (e) {
        failed++;
        lastError = e.toString().replaceFirst('Exception: ', '');
        debugPrint('[APPLE_IAP_RESTORE_WARN] ${purchase.productID}: $e');
      }
    }

    try {
      final iap = _iap;
      if (!await iap.isAvailable()) {
        return const AppleIapRestoreResult(
          status: AppleIapRestoreStatus.failed,
          message: 'App Store purchases are unavailable on this device.',
        );
      }

      // Subscribe (via the shared listener) BEFORE asking StoreKit to restore
      // so no restored transaction can be missed.
      startTransactionObserver();
      _foreground = _ForegroundSession(
        claims: (purchase) => purchase.status == PurchaseStatus.restored,
        handle: (purchase) => tasks.add(restoreOne(purchase)),
      );

      Object? restoreError;
      try {
        await iap.restorePurchases();
      } catch (e) {
        restoreError = e;
      }

      // Let late deliveries arrive, then wait for every verification.
      await Future<void>.delayed(_restoreSettleDelay);
      await Future.wait(tasks);

      if (restored > 0) {
        return AppleIapRestoreResult(
          status: AppleIapRestoreStatus.restored,
          restoredCount: restored,
          failedCount: failed,
          message: failed == 0
              ? 'Your previous purchases have been restored.'
              : 'Some purchases were restored, but $failed could not be verified. Please try again later.',
        );
      }
      if (failed > 0) {
        return AppleIapRestoreResult(
          status: AppleIapRestoreStatus.failed,
          failedCount: failed,
          message:
              'Could not verify your purchases: ${lastError ?? 'please try again.'}',
        );
      }
      if (restoreError != null) {
        return AppleIapRestoreResult(
          status: AppleIapRestoreStatus.failed,
          message: 'Unable to restore purchases. Please try again.',
        );
      }
      return const AppleIapRestoreResult(
        status: AppleIapRestoreStatus.nothingToRestore,
        message: 'No previous purchases found.',
      );
    } catch (e) {
      return AppleIapRestoreResult(
        status: AppleIapRestoreStatus.failed,
        message: 'Unable to restore purchases: $e',
      );
    } finally {
      _foreground = null;
      _isPurchaseInProgress = false;
    }
  }

  Future<Map<String, dynamic>> _verifyOnBackend({
    required PurchaseDetails purchase,
    required String purchaseType,
    dynamic planId,
    required String billingCycle,
    int? credits,
    String? activationDate,
  }) async {
    final txId =
        purchase.purchaseID ?? 'apple_${DateTime.now().millisecondsSinceEpoch}';
    final signedData = purchase.verificationData.serverVerificationData;

    final response = await _dio.post(
      AppUrl.appleIapVerify,
      data: {
        'productId': purchase.productID,
        'transactionId': txId,
        'signedTransactionInfo': signedData,
        'purchaseType': purchaseType,
        'planId': ?planId,
        'billingCycle': billingCycle,
        'credits': ?credits,
        if (activationDate != null && activationDate.isNotEmpty)
          'activationDate': activationDate,
      },
    );

    final body = response.data;
    if (body is Map<String, dynamic> && body['success'] == true) {
      final data = body['data'];
      if (data is Map<String, dynamic>) return data;
      return body;
    }

    throw Exception(
      (body is Map ? body['message']?.toString() : null) ??
          'Backend rejected Apple transaction verification.',
    );
  }
}
