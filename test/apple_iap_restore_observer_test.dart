import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:quickboom_crm_customer/core/services/apple_iap_service.dart';
import 'package:quickboom_crm_customer/core/utils/payment_platform.dart';

const _monthly = 'com.qbsuite.qbCustomer.plan.growth.monthly';
const _yearly = 'com.qbsuite.qbCustomer.plan.growth.yearly';
const _credits = 'com.qbsuite.qbCustomer.aicredits.25';

class _FakePurchase extends PurchaseDetails {
  _FakePurchase(
    String productId,
    PurchaseStatus purchaseStatus, {
    String? id,
    bool pendingComplete = true,
  }) : super(
         purchaseID: id,
         productID: productId,
         verificationData: PurchaseVerificationData(
           localVerificationData: '',
           serverVerificationData: 'header.payload.signature',
           source: 'app_store',
         ),
         transactionDate: '1',
         status: purchaseStatus,
       ) {
    pendingCompletePurchase = pendingComplete;
  }
}

class _FakeIap extends Fake implements InAppPurchase {
  final controller = StreamController<List<PurchaseDetails>>.broadcast();
  final completed = <String>[];

  /// What `restorePurchases()` delivers on the stream.
  List<PurchaseDetails> toRestore = const [];

  /// What `buyNonConsumable()` / `buyConsumable()` delivers on the stream.
  List<PurchaseDetails> onBuy = const [];

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => controller.stream;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> identifiers,
  ) async => ProductDetailsResponse(
    productDetails: [
      for (final id in identifiers)
        ProductDetails(
          id: id,
          title: id,
          description: '',
          price: '₹100',
          rawPrice: 100,
          currencyCode: 'INR',
        ),
    ],
    notFoundIDs: const [],
  );

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    scheduleMicrotask(() => controller.add(onBuy));
    return true;
  }

  @override
  Future<bool> buyConsumable({
    required PurchaseParam purchaseParam,
    bool autoConsume = true,
  }) => buyNonConsumable(purchaseParam: purchaseParam);

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completed.add(purchase.purchaseID!);
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {
    controller.add(toRestore);
  }
}

/// Records every request and answers with success or a backend rejection.
class _FakeBackend implements HttpClientAdapter {
  final requests = <Map<String, dynamic>>[];
  bool accept = true;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(Map<String, dynamic>.from(options.data as Map));
    final body = accept
        ? {
            'success': true,
            'data': {'transactionId': 'tx-ok'},
          }
        : {'success': false, 'message': 'rejected'};
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Lets Dio finish its request/response turns (it needs more than one event-loop turn).
Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 50));

void main() {
  late _FakeIap iap;
  late _FakeBackend backend;
  late AppleIapService service;

  setUp(() {
    PaymentPlatform.debugIsIOSOverride = true;
    iap = _FakeIap();
    backend = _FakeBackend();
    service = AppleIapService(
      Dio()..httpClientAdapter = backend,
      iap: iap,
      restoreSettleDelay: Duration.zero,
    );
  });

  tearDown(() {
    service.dispose();
    PaymentPlatform.debugIsIOSOverride = null;
  });

  group('product ID helpers', () {
    test('detect consumables, cycles and credit counts', () {
      expect(AppleIapService.isConsumableProductId(_credits), isTrue);
      expect(AppleIapService.isConsumableProductId(_monthly), isFalse);
      expect(AppleIapService.billingCycleFromProductId(_yearly), 'YEARLY');
      expect(AppleIapService.billingCycleFromProductId(_monthly), 'MONTHLY');
      expect(AppleIapService.creditsFromProductId(_credits), 25);
      expect(AppleIapService.creditsFromProductId(_monthly), isNull);
    });
  });

  group('PaymentPlatform', () {
    test('offline payment is only allowed off iOS', () {
      expect(PaymentPlatform.offlinePaymentAllowed, isFalse);
      expect(
        PaymentPlatform.onlinePaymentUnavailableMessage,
        'Purchase is currently unavailable.',
      );
      PaymentPlatform.debugIsIOSOverride = false;
      expect(PaymentPlatform.offlinePaymentAllowed, isTrue);
      expect(
        PaymentPlatform.onlinePaymentUnavailableMessage,
        'Online payment is currently disabled.',
      );
    });
  });

  group('restorePurchases', () {
    test('verifies restored subscriptions, then finishes them once', () async {
      iap.toRestore = [
        _FakePurchase(
          _yearly,
          PurchaseStatus.restored,
          id: '100',
          pendingComplete: false, // StoreKit 2 reports restored this way
        ),
        _FakePurchase(_credits, PurchaseStatus.restored, id: '101'),
      ];

      final result = await service.restorePurchases();

      expect(result.status, AppleIapRestoreStatus.restored);
      expect(result.restoredCount, 1);
      // The consumable is skipped entirely: not verified, not finished.
      expect(backend.requests, hasLength(1));
      expect(backend.requests.single['productId'], _yearly);
      expect(backend.requests.single['purchaseType'], 'SUBSCRIPTION');
      expect(backend.requests.single['billingCycle'], 'YEARLY');
      expect(backend.requests.single.containsKey('planId'), isFalse);
      expect(iap.completed, ['100']);
    });

    test('does not finish a transaction the backend rejected', () async {
      backend.accept = false;
      iap.toRestore = [_FakePurchase(_monthly, PurchaseStatus.restored, id: '7')];

      final result = await service.restorePurchases();

      expect(result.status, AppleIapRestoreStatus.failed);
      expect(result.failedCount, 1);
      expect(iap.completed, isEmpty);
    });

    test('reports when there is nothing to restore', () async {
      iap.toRestore = const [];
      final result = await service.restorePurchases();
      expect(result.status, AppleIapRestoreStatus.nothingToRestore);
      expect(result.message, 'No previous purchases found.');
      expect(backend.requests, isEmpty);
    });

    test('never leaves the in-progress guard stuck', () async {
      backend.accept = false;
      iap.toRestore = [_FakePurchase(_monthly, PurchaseStatus.restored, id: '7')];
      await service.restorePurchases();

      backend.accept = true;
      final second = await service.restorePurchases();
      expect(second.status, AppleIapRestoreStatus.restored);
      expect(iap.completed, ['7']);
    });

    test('is a no-op failure off iOS', () async {
      PaymentPlatform.debugIsIOSOverride = false;
      final result = await service.restorePurchases();
      expect(result.status, AppleIapRestoreStatus.failed);
      expect(backend.requests, isEmpty);
    });
  });

  group('app-wide transaction observer', () {
    test('parks transactions until a customer is signed in', () async {
      service.startTransactionObserver();
      iap.controller.add([_FakePurchase(_monthly, PurchaseStatus.purchased, id: '1')]);
      await _settle();
      expect(backend.requests, isEmpty);
      expect(iap.completed, isEmpty);

      service.setCustomerSessionActive(true);
      await _settle();
      await _settle();

      expect(backend.requests, hasLength(1));
      expect(backend.requests.single['purchaseType'], 'SUBSCRIPTION');
      expect(iap.completed, ['1']);
    });

    test('finishes each transaction once even if delivered twice', () async {
      service
        ..startTransactionObserver()
        ..startTransactionObserver() // idempotent: still one subscription
        ..setCustomerSessionActive(true);

      final purchase = _FakePurchase(_credits, PurchaseStatus.purchased, id: '2');
      iap.controller.add([purchase, purchase]);
      await _settle();
      await _settle();
      iap.controller.add([purchase]);
      await _settle();
      await _settle();

      expect(iap.completed, ['2']);
      expect(backend.requests.first['purchaseType'], 'AI_CREDITS');
      expect(backend.requests.first['credits'], 25);
    });

    test('leaves a rejected transaction unfinished and retries it later', () async {
      backend.accept = false;
      service
        ..startTransactionObserver()
        ..setCustomerSessionActive(true);
      iap.controller.add([_FakePurchase(_monthly, PurchaseStatus.purchased, id: '3')]);
      await _settle();
      await _settle();
      expect(iap.completed, isEmpty);

      backend.accept = true;
      await service.retryPendingTransactions();
      expect(iap.completed, ['3']);
    });

    test('an active purchase and the observer never both handle a transaction',
        () async {
      service
        ..startTransactionObserver()
        ..setCustomerSessionActive(true);
      iap.onBuy = [_FakePurchase(_monthly, PurchaseStatus.purchased, id: '9')];

      final result = await service.purchaseProduct(
        productId: _monthly,
        purchaseType: 'SUBSCRIPTION',
        planId: 5,
        billingCycle: 'MONTHLY',
      );
      await _settle();

      expect(result.isSuccess, isTrue);
      expect(backend.requests, hasLength(1));
      expect(backend.requests.single['planId'], 5);
      expect(iap.completed, ['9']);

      // The guard is released: a restore can run right after.
      iap.toRestore = const [];
      final restore = await service.restorePurchases();
      expect(restore.status, AppleIapRestoreStatus.nothingToRestore);
    });
  });
}
