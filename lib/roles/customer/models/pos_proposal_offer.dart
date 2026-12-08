import 'package:quickboom_crm_customer/roles/customer/models/customer_plan_model.dart';

/// Admin POS proposal offered to the logged-in customer (GET /customer/pos-proposal).
/// All values come from the proposal saved when it was sent, never the live catalog.
class PosProposalOffer {
  final int proposalId;
  final String proposalNumber;
  final String status;
  final int? planId;
  final String planName;
  final String? planCode;
  final String? planDescription;
  final List<String> features;
  final int? userLimit;
  final int? leadLimit;
  final String? storageQuota;
  final String? duration;
  final SubscriptionBillingCycle? billingCycle;
  final String? billingCycleLabel;
  final int? durationMonths;
  final double originalPrice;
  final String discountType;
  final double discountValue;
  final double discountAmount;
  final double? finalPayableAmount;
  final double? taxAmount;
  final double? totalWithTax;
  final String currency;
  final String? proposalExpiryDate;
  final String paymentStatus;
  final String? subscriptionStatus;
  final bool payable;
  final String? message;

  const PosProposalOffer({
    required this.proposalId,
    required this.proposalNumber,
    required this.status,
    this.planId,
    required this.planName,
    this.planCode,
    this.planDescription,
    required this.features,
    this.userLimit,
    this.leadLimit,
    this.storageQuota,
    this.duration,
    this.billingCycle,
    this.billingCycleLabel,
    this.durationMonths,
    required this.originalPrice,
    required this.discountType,
    required this.discountValue,
    required this.discountAmount,
    this.finalPayableAmount,
    this.taxAmount,
    this.totalWithTax,
    required this.currency,
    this.proposalExpiryDate,
    required this.paymentStatus,
    this.subscriptionStatus,
    required this.payable,
    this.message,
  });

  bool get isPaid => paymentStatus.toUpperCase() == 'PAID';

  String get discountLabel => discountType.toUpperCase() == 'PERCENTAGE'
      ? '${discountValue % 1 == 0 ? discountValue.toStringAsFixed(0) : discountValue.toStringAsFixed(2)}%'
      : 'Flat';

  factory PosProposalOffer.fromJson(Map<String, dynamic> json) {
    double? toDouble(dynamic v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
    int? toInt(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
    final quotas = json['quotas'] is Map ? Map<String, dynamic>.from(json['quotas'] as Map) : const <String, dynamic>{};
    final cycleRaw = json['billingCycle']?.toString();
    return PosProposalOffer(
      proposalId: toInt(json['proposalId']) ?? 0,
      proposalNumber: json['proposalNumber']?.toString() ?? '',
      status: (json['status']?.toString() ?? '').toUpperCase(),
      planId: toInt(json['planId']),
      planName: json['planName']?.toString() ?? 'Proposed Plan',
      planCode: json['planCode']?.toString(),
      planDescription: json['planDescription']?.toString(),
      features: (json['features'] is List ? json['features'] as List : const [])
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(),
      userLimit: toInt(quotas['userLimit']),
      leadLimit: toInt(quotas['leadLimit']),
      storageQuota: quotas['storageQuota']?.toString(),
      duration: quotas['duration']?.toString(),
      billingCycle: cycleRaw == null ? null : SubscriptionBillingCycle.fromString(cycleRaw),
      billingCycleLabel: json['billingCycleLabel']?.toString(),
      durationMonths: toInt(json['durationMonths']),
      originalPrice: toDouble(json['originalPrice']) ?? 0,
      discountType: json['discountType']?.toString() ?? 'PERCENTAGE',
      discountValue: toDouble(json['discountValue']) ?? 0,
      discountAmount: toDouble(json['discountAmount']) ?? 0,
      finalPayableAmount: toDouble(json['finalPayableAmount']),
      taxAmount: toDouble(json['taxAmount']),
      totalWithTax: toDouble(json['totalWithTax']),
      currency: json['currency']?.toString() ?? 'INR',
      proposalExpiryDate: json['proposalExpiryDate']?.toString(),
      paymentStatus: json['paymentStatus']?.toString() ?? 'PENDING',
      subscriptionStatus: json['subscriptionStatus']?.toString(),
      payable: json['payable'] == true,
      message: json['message']?.toString(),
    );
  }

  /// Checkout plan priced only for the proposal's billing cycle, at the saved
  /// final payable amount (the checkout adds GST, like every online plan payment).
  SubscriptionPlan? toCheckoutPlan() {
    final amount = finalPayableAmount;
    final cycle = billingCycle;
    if (planId == null || amount == null || amount <= 0 || cycle == null) return null;
    return SubscriptionPlan(
      id: planId.toString(),
      name: planName,
      subtitle: proposalNumber,
      code: planCode ?? proposalNumber,
      description: planDescription ?? '',
      monthlyPrice: cycle == SubscriptionBillingCycle.monthly ? amount : 0,
      quarterlyPrice: cycle == SubscriptionBillingCycle.quarterly ? amount : null,
      halfYearlyPrice: cycle == SubscriptionBillingCycle.halfYearly ? amount : null,
      yearlyPrice: cycle == SubscriptionBillingCycle.yearly ? amount : 0,
      currency: currency,
      features: features,
      userLimit: userLimit,
      leadLimit: leadLimit,
    );
  }
}
