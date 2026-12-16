import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Single home for platform-specific payment rules.
///
/// App Store Review Guideline 3.1.1 requires digital purchases on iOS to go
/// through Apple's In-App Purchase, and the app must not steer people to other
/// payment routes (bank transfer, UTR/reference entry, "online payment"
/// gateways, ...). Every purchase screen asks this class instead of checking
/// `Platform.isIOS` itself, so the rule lives in exactly one place.
///
/// Android behaviour (Razorpay + offline bank transfer) is unchanged.
class PaymentPlatform {
  PaymentPlatform._();

  /// Lets tests exercise the iOS rules on a non-iOS host.
  @visibleForTesting
  static bool? debugIsIOSOverride;

  /// True when running as an iOS app (never true on web).
  static bool get isIOS => debugIsIOSOverride ?? (!kIsWeb && Platform.isIOS);

  /// Offline / bank-transfer / cash payment requests are not offered on iOS.
  static bool get offlinePaymentAllowed => !isIOS;

  /// Shown when the only purchase route is switched off.
  static String get onlinePaymentUnavailableMessage => isIOS
      ? 'Purchase is currently unavailable.'
      : 'Online payment is currently disabled.';

  /// Returned/thrown if an offline payment is somehow requested on iOS.
  static const String offlineUnavailableMessage =
      'This payment option is not available on this device. '
      'Please purchase through the App Store.';
}
