import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:remixicon/remixicon.dart';
import 'package:quickboom_crm_customer/core/theme/app_colors.dart';
import 'package:quickboom_crm_customer/roles/customer/models/customer_plan_entry.dart';

/// A customer's own plan (any channel) with accurate payment + subscription status.
class CustomerPlanEntryCard extends StatelessWidget {
  final CustomerPlanEntry entry;
  final bool busy;
  final VoidCallback? onPay;
  final void Function(PlanPayment payment)? onDownloadReceipt;

  const CustomerPlanEntryCard({
    super.key,
    required this.entry,
    this.busy = false,
    this.onPay,
    this.onDownloadReceipt,
  });

  static String _money(double v) {
    final s = v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2);
    final parts = s.split('.');
    final digits = parts.first;
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final fromEnd = digits.length - i;
      buf.write(digits[i]);
      if (fromEnd > 1 &&
          (fromEnd == 4 || (fromEnd > 4 && (fromEnd - 3) % 2 == 0))) {
        buf.write(',');
      }
    }
    return '₹$buf${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  static String _date(DateTime? d) {
    if (d == null) return '—';
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  ({String label, Color color}) get _payBadge {
    switch (entry.paymentStatus) {
      case 'PAID':
        return (label: 'PAID', color: AppColors.success);
      case 'PARTIALLY_PAID':
        return (label: 'PARTIALLY PAID', color: AppColors.warning);
      case 'PAYMENT_FAILED':
        return (label: 'PAYMENT FAILED', color: AppColors.error);
      case 'REFUNDED':
        return (label: 'REFUNDED', color: AppColors.textSecondary);
      default:
        return (label: 'UNPAID', color: AppColors.warning);
    }
  }

  ({String label, Color color}) get _subBadge {
    switch (entry.subscriptionStatus) {
      case 'ACTIVE':
        return (label: 'ACTIVE', color: AppColors.success);
      case 'UPCOMING':
        return (label: 'UPCOMING', color: AppColors.primary);
      case 'PENDING_PAYMENT':
        return (label: 'PENDING PAYMENT', color: AppColors.warning);
      case 'PROPOSAL_SENT':
        return (label: 'PENDING PAYMENT', color: AppColors.warning);
      case 'PAST_DUE':
        return (label: 'PAST DUE', color: AppColors.error);
      case 'TRIAL':
        return (label: 'TRIAL', color: AppColors.primary);
      case 'EXPIRED':
        return (label: 'EXPIRED', color: AppColors.textSecondary);
      case 'CANCELLED':
        return (label: 'CANCELLED', color: AppColors.textSecondary);
      default:
        return (
          label: entry.subscriptionStatus,
          color: AppColors.textSecondary,
        );
    }
  }

  Widget _chip(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: GoogleFonts.outfit(
        fontSize: 10,
        fontWeight: FontWeight.w800,
        color: color,
        letterSpacing: 0.4,
      ),
    ),
  );

  Widget _kv(String k, String v, {Color? color, bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2.5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          k,
          style: GoogleFonts.outfit(
            fontSize: 12,
            color: AppColors.textSecondary,
          ),
        ),
        Flexible(
          child: Text(
            v,
            textAlign: TextAlign.end,
            style: GoogleFonts.outfit(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pay = _payBadge;
    final sub = _subBadge;
    final dim = entry.isHistorical;
    final payLabel = entry.canRetryPayment
        ? 'Retry Payment'
        : entry.isProposal
        ? 'Pay Now ${_money(entry.balanceAmount)}'
        : entry.paidAmount > 0
        ? 'Pay Remaining Amount ${_money(entry.nextDueAmount ?? entry.balanceAmount)}'
        : 'Pay Now ${_money(entry.nextDueAmount ?? entry.balanceAmount)}';

    return Opacity(
      opacity: dim ? 0.78 : 1,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: entry.isActive
                ? AppColors.success.withValues(alpha: 0.5)
                : AppColors.borderLight,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.planName,
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${entry.sourceLabel}${entry.invoiceNo != null ? ' • ${entry.invoiceNo}' : ''}${entry.proposalNumber != null ? ' • ${entry.proposalNumber}' : ''}',
                        style: GoogleFonts.outfit(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _chip(pay.label, pay.color),
                    const SizedBox(height: 4),
                    _chip(sub.label, sub.color),
                  ],
                ),
              ],
            ),
            if (entry.features.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in entry.features.take(6))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Remix.check_line,
                            size: 12,
                            color: AppColors.primaryDark,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            f,
                            style: GoogleFonts.outfit(
                              fontSize: 11,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (entry.features.length > 6)
                    Text(
                      '+${entry.features.length - 6} more',
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            const Divider(height: 1, color: AppColors.borderLight),
            const SizedBox(height: 8),
            _kv(
              entry.isProposal ? 'Proposal date' : 'Purchase date',
              _date(entry.purchaseDate),
            ),
            if (entry.pricing != null) ...[
              _kv('Original price', _money(entry.pricing!.originalPrice)),
              if (entry.pricing!.discountAmount > 0)
                _kv(
                  entry.pricing!.discountLabel,
                  '-${_money(entry.pricing!.discountAmount)}',
                  color: AppColors.success,
                ),
              if (entry.pricing!.taxAmount > 0)
                _kv(entry.pricing!.taxLabel, '+${_money(entry.pricing!.taxAmount)}'),
              if (entry.pricing!.extraCharges > 0)
                _kv('Extra charges', '+${_money(entry.pricing!.extraCharges)}'),
              _kv('Final payable', _money(entry.totalAmount), bold: true),
            ] else
              _kv('Total plan amount', _money(entry.totalAmount)),
            if (!entry.isProposal &&
                entry.totalAmount > 0 &&
                entry.paidAmount > 0 &&
                entry.balanceAmount > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: entry.paidFraction,
                        minHeight: 7,
                        backgroundColor: AppColors.borderLight,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${(entry.paidFraction * 100).round()}% paid',
                      style: GoogleFonts.outfit(
                        fontSize: 10.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            _kv(
              'Amount paid',
              _money(entry.paidAmount),
              color: entry.paidAmount > 0 ? AppColors.success : null,
            ),
            _kv(
              'Remaining balance',
              _money(entry.balanceAmount),
              color: entry.balanceAmount > 0 ? AppColors.warning : null,
              bold: entry.balanceAmount > 0,
            ),
            if (entry.startDate != null)
              _kv('Start date', _date(entry.startDate)),
            if (entry.endDate != null) _kv('End date', _date(entry.endDate)),
            if (entry.nextDueDate != null && entry.balanceAmount > 0)
              _kv(
                'Next Payment Date',
                '${_date(entry.nextDueDate)}${entry.nextDueAmount != null ? ' • ${_money(entry.nextDueAmount!)}' : ''}',
              ),
            if (entry.validUntil != null &&
                entry.isProposal &&
                !entry.isHistorical)
              _kv('Valid until', entry.validUntil!),
            if (entry.isActive && entry.calendarStatus != null)
              _kv(
                'Content calendar',
                entry.calendarReady ? 'Ready' : 'Being prepared',
              ),
            if (entry.payments.isNotEmpty)
              _PaymentHistory(entry: entry, onDownload: onDownloadReceipt),
            if (entry.message != null) ...[
              const SizedBox(height: 6),
              Text(
                entry.message!,
                style: GoogleFonts.outfit(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (entry.canPayNow) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: busy ? null : onPay,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: busy
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              entry.canRetryPayment
                                  ? Remix.refresh_line
                                  : Remix.secure_payment_line,
                              size: 17,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                payLabel,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.outfit(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaymentHistory extends StatelessWidget {
  final CustomerPlanEntry entry;
  final void Function(PlanPayment payment)? onDownload;
  const _PaymentHistory({required this.entry, this.onDownload});

  Color _color(String s) => s == 'SUCCESS'
      ? AppColors.success
      : (s == 'FAILED' ? AppColors.error : AppColors.warning);

  String _label(String s) => s == 'SUCCESS'
      ? 'Paid'
      : s == 'PENDING_VERIFICATION'
      ? 'Verifying'
      : s[0] + s.substring(1).toLowerCase();

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          dense: true,
          title: Text(
            'Payment history (${entry.payments.length})',
            style: GoogleFonts.outfit(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          children: [
            for (final p in entry.payments)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${CustomerPlanEntryCard._money(p.amount)} • ${p.method ?? 'Payment'}',
                            style: GoogleFonts.outfit(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            '${CustomerPlanEntryCard._date(p.date)}${p.transactionId != null ? ' • ${p.transactionId}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.outfit(
                              fontSize: 10.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _label(p.status),
                      style: GoogleFonts.outfit(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _color(p.status),
                      ),
                    ),
                    if (p.receiptId != null && onDownload != null)
                      IconButton(
                        tooltip: 'Download receipt',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Remix.download_2_line,
                          size: 18,
                          color: AppColors.primaryDark,
                        ),
                        onPressed: () => onDownload!(p),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
