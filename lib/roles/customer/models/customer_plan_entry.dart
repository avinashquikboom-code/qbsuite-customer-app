/// One payment transaction of a plan. Only successful ones have a [receiptId].
class PlanPayment {
  final String id;
  final String? receiptId;
  final double amount;
  final DateTime? date;
  final String? method;
  final String status; // SUCCESS | FAILED | REFUNDED | PENDING_VERIFICATION ...
  final String? transactionId;

  const PlanPayment({
    required this.id,
    this.receiptId,
    required this.amount,
    this.date,
    this.method,
    required this.status,
    this.transactionId,
  });

  factory PlanPayment.fromJson(Map<String, dynamic> j) => PlanPayment(
    id: '${j['id']}',
    receiptId: j['receiptId']?.toString(),
    amount: CustomerPlanEntry._num(j['amount']),
    date: CustomerPlanEntry._date(j['date']),
    method: j['method']?.toString(),
    status: '${j['status'] ?? ''}',
    transactionId: j['transactionId']?.toString(),
  );
}

/// POS pricing breakdown exactly as persisted by the backend (never recomputed in the app):
/// originalPrice - discountAmount + taxAmount + extraCharges + roundOff = finalPayable.
class PlanPricing {
  final String source; // POS_INVOICE | POS_PROPOSAL
  final double originalPrice;
  final double? unitPrice;
  final int? quantity;
  final String? billingCycle;
  final String? discountType; // PERCENTAGE | FLAT
  final double? discountValue;
  final double discountAmount;
  final double? taxRate;
  final double taxAmount;
  final double extraCharges;
  final double roundOff;
  final double finalPayable;
  final double amountPaid;
  final double outstanding;

  const PlanPricing({
    required this.source,
    required this.originalPrice,
    this.unitPrice,
    this.quantity,
    this.billingCycle,
    this.discountType,
    this.discountValue,
    required this.discountAmount,
    this.taxRate,
    required this.taxAmount,
    required this.extraCharges,
    required this.roundOff,
    required this.finalPayable,
    required this.amountPaid,
    required this.outstanding,
  });

  String get discountLabel {
    final v = discountValue;
    if (discountType?.toUpperCase() == 'PERCENTAGE' && v != null && v > 0) {
      return 'Discount (${v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(2)}%)';
    }
    return 'Discount';
  }

  String get taxLabel {
    final r = taxRate;
    if (r == null || r <= 0) return 'Tax';
    return 'GST (${r % 1 == 0 ? r.toStringAsFixed(0) : r.toStringAsFixed(2)}%)';
  }

  static PlanPricing? tryParse(dynamic j) {
    if (j is! Map) return null;
    double n(dynamic v) => CustomerPlanEntry._num(v);
    double? nn(dynamic v) => v == null ? null : CustomerPlanEntry._num(v);
    return PlanPricing(
      source: '${j['source'] ?? ''}',
      originalPrice: n(j['originalPrice']),
      unitPrice: nn(j['unitPrice']),
      quantity: CustomerPlanEntry._int(j['quantity']),
      billingCycle: j['billingCycle']?.toString(),
      discountType: j['discountType']?.toString(),
      discountValue: nn(j['discountValue']),
      discountAmount: n(j['discountAmount']),
      taxRate: nn(j['taxRate']),
      taxAmount: n(j['taxAmount']),
      extraCharges: n(j['extraCharges']),
      roundOff: n(j['roundOff']),
      finalPayable: n(j['finalPayable']),
      amountPaid: n(j['amountPaid']),
      outstanding: n(j['outstanding']),
    );
  }
}

/// One row of GET /customer/my-plans: a plan the authenticated customer owns or was offered,
/// whatever channel it came from (POS bill, Admin POS proposal, lead proposal, app purchase).
/// Every value is computed by the backend from existing records; the app never derives money.
class CustomerPlanEntry {
  final String key;
  final String entryType; // SUBSCRIPTION | PROPOSAL
  final int? subscriptionId;
  final int? planId;
  final String planName;
  final List<String> features;
  final String? billingCycle;
  final String source; // POS | PROPOSAL | CUSTOMER_APP | CUSTOM
  final String sourceLabel;
  final int? proposalId;
  final String? proposalNumber;
  final String? invoiceNo;
  final DateTime? purchaseDate;
  final double totalAmount;
  final double paidAmount;
  final double balanceAmount;
  final String paymentStatus; // PAID | PARTIALLY_PAID | PAYMENT_PENDING | PAYMENT_FAILED | REFUNDED
  final String subscriptionStatus; // ACTIVE | UPCOMING | PENDING_PAYMENT | PROPOSAL_SENT | PAST_DUE | TRIAL | EXPIRED | CANCELLED
  final bool isActive;
  final DateTime? startDate;
  final DateTime? endDate;
  final DateTime? nextDueDate;
  final double? nextDueAmount;
  final bool canPayNow;
  final bool canRetryPayment;
  final String? payActionType; // POS_PROPOSAL | LEAD_PROPOSAL | BALANCE
  final String? message;
  final String? validUntil;
  final bool calendarReady;
  final String? calendarStatus;
  final int receiptCount;
  final List<PlanPayment> payments;
  final PlanPricing? pricing;

  const CustomerPlanEntry({
    required this.key,
    required this.entryType,
    this.subscriptionId,
    this.planId,
    required this.planName,
    this.features = const [],
    this.billingCycle,
    required this.source,
    required this.sourceLabel,
    this.proposalId,
    this.proposalNumber,
    this.invoiceNo,
    this.purchaseDate,
    required this.totalAmount,
    required this.paidAmount,
    required this.balanceAmount,
    required this.paymentStatus,
    required this.subscriptionStatus,
    required this.isActive,
    this.startDate,
    this.endDate,
    this.nextDueDate,
    this.nextDueAmount,
    required this.canPayNow,
    required this.canRetryPayment,
    this.payActionType,
    this.message,
    this.validUntil,
    this.calendarReady = false,
    this.calendarStatus,
    this.receiptCount = 0,
    this.payments = const [],
    this.pricing,
  });

  /// 0..1 share of the plan total already received (server-calculated amounts).
  double get paidFraction => totalAmount <= 0 ? 0 : (paidAmount / totalAmount).clamp(0.0, 1.0);

  bool get isProposal => entryType == 'PROPOSAL';
  bool get isHistorical =>
      subscriptionStatus == 'EXPIRED' || subscriptionStatus == 'CANCELLED';

  static double _num(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
  static DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
  static int? _int(dynamic v) => v is num ? v.toInt() : int.tryParse('$v');

  factory CustomerPlanEntry.fromJson(Map<String, dynamic> j) {
    final action = j['payAction'];
    return CustomerPlanEntry(
      key: '${j['key']}',
      entryType: '${j['entryType'] ?? 'SUBSCRIPTION'}',
      subscriptionId: _int(j['subscriptionId']),
      planId: _int(j['planId']),
      planName: '${j['planName'] ?? 'Plan'}',
      features: (j['features'] is List)
          ? (j['features'] as List).map((e) => '$e').toList()
          : const [],
      billingCycle: j['billingCycle']?.toString(),
      source: '${j['source'] ?? 'CUSTOMER_APP'}',
      sourceLabel: '${j['sourceLabel'] ?? j['source'] ?? ''}',
      proposalId: _int(j['proposalId']),
      proposalNumber: j['proposalNumber']?.toString(),
      invoiceNo: j['invoiceNo']?.toString(),
      purchaseDate: _date(j['purchaseDate']),
      totalAmount: _num(j['totalAmount']),
      paidAmount: _num(j['paidAmount']),
      balanceAmount: _num(j['balanceAmount']),
      paymentStatus: '${j['paymentStatus'] ?? 'PAYMENT_PENDING'}',
      subscriptionStatus: '${j['subscriptionStatus'] ?? ''}',
      isActive: j['isActive'] == true,
      startDate: _date(j['startDate']),
      endDate: _date(j['endDate']),
      nextDueDate: _date(j['nextDueDate']),
      nextDueAmount: j['nextDueAmount'] == null ? null : _num(j['nextDueAmount']),
      canPayNow: j['canPayNow'] == true,
      canRetryPayment: j['canRetryPayment'] == true,
      payActionType: action is Map ? action['type']?.toString() : null,
      message: j['message']?.toString(),
      validUntil: j['validUntil']?.toString(),
      calendarReady: j['calendarReady'] == true,
      calendarStatus: j['calendarStatus']?.toString(),
      receiptCount: j['receipts'] is List ? (j['receipts'] as List).length : 0,
      payments: j['payments'] is List
          ? (j['payments'] as List)
                .whereType<Map>()
                .map((e) => PlanPayment.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
      pricing: PlanPricing.tryParse(j['pricing']),
    );
  }
}
