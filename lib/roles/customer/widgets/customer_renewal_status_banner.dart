import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:remixicon/remixicon.dart';
import 'package:quickboom_crm_customer/roles/customer/models/customer_plan_model.dart';
import 'package:quickboom_crm_customer/roles/customer/viewmodels/customer_subscription_viewmodel.dart';

/// Dynamic Banner driven entirely by GET /subscriptions/renewal-status
class CustomerRenewalStatusBanner extends ConsumerWidget {
  final void Function(int tabIndex)? onNavigateToPlans;

  const CustomerRenewalStatusBanner({super.key, this.onNavigateToPlans});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final renewalAsync = ref.watch(customerRenewalStatusProvider);

    return renewalAsync.when(
      data: (renewal) => renewal != null
          ? _buildBanner(context, ref, renewal)
          : const SizedBox.shrink(),
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }

  Widget _buildBanner(
    BuildContext context,
    WidgetRef ref,
    RenewalStatus renewal,
  ) {
    final status = renewal.status.toUpperCase();

    // A customer without any subscription has no renewal context to report.
    if (status == 'NO_SUBSCRIPTION') return const SizedBox.shrink();

    if (status == 'BUFFER_PERIOD') {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFDE68A), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.amber.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Remix.timer_flash_line,
                    color: Color(0xFFD97706),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Renewal Required',
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF92400E),
                        ),
                      ),
                      Text(
                        'Your plan renewal is pending.',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: const Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (renewal.bufferEndDate != null)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Remix.calendar_event_line,
                      size: 14,
                      color: Color(0xFFD97706),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Renew before ${renewal.bufferEndDate} (${renewal.daysRemaining} days remaining)',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF92400E),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Remix.arrow_right_line, size: 16),
                label: Text(
                  'Renew Now (${renewal.nextInstallment != null ? '₹${renewal.nextInstallment!.amount.toStringAsFixed(0)}' : 'Next Installment'})',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                onPressed: () {
                  if (onNavigateToPlans != null) {
                    onNavigateToPlans!(1); // Navigate to Plans tab
                  }
                },
              ),
            ),
          ],
        ),
      );
    }

    if (status == 'RENEWAL_FAILED' ||
        status == 'EXPIRED' ||
        renewal.newPlanRequired) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFECACA), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.red.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Remix.close_circle_line,
                    color: Color(0xFFDC2626),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Renewal Failed',
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF991B1B),
                        ),
                      ),
                      Text(
                        'Your installment renewal period has expired.',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: const Color(0xFFB91C1C),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'You must start a new plan to continue.',
              style: GoogleFonts.outfit(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF7F1D1D),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Original Plan Value',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      color: Colors.grey[700],
                    ),
                  ),
                  Text(
                    renewal.originalPlanValue > 0
                        ? '₹${renewal.originalPlanValue.toStringAsFixed(0)}'
                        : 'Unavailable',
                    style: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Remix.shopping_bag_3_line, size: 16),
                label: Text(
                  renewal.originalPlanValue > 0
                      ? 'Start New Plan (₹${renewal.originalPlanValue.toStringAsFixed(0)})'
                      : 'Start New Plan',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                onPressed: () {
                  if (onNavigateToPlans != null) {
                    onNavigateToPlans!(1); // Navigate to Plans tab
                  }
                },
              ),
            ),
          ],
        ),
      );
    }

    if (status == 'PENDING_PAYMENT' ||
        status == 'PARTIAL_PAYMENT' ||
        status == 'OVERDUE') {
      final isOverdue = status == 'OVERDUE';
      final isPartial = status == 'PARTIAL_PAYMENT';
      final bgColor = isOverdue
          ? const Color(0xFFFEF2F2)
          : const Color(0xFFFFFBEB);
      final borderColor = isOverdue
          ? const Color(0xFFFECACA)
          : const Color(0xFFFDE68A);
      final iconBg = isOverdue
          ? const Color(0xFFFEE2E2)
          : const Color(0xFFFEF3C7);
      final accentColor = isOverdue
          ? const Color(0xFFDC2626)
          : const Color(0xFFD97706);
      final titleColor = isOverdue
          ? const Color(0xFF991B1B)
          : const Color(0xFF92400E);
      final subtitleColor = isOverdue
          ? const Color(0xFFB91C1C)
          : const Color(0xFFB45309);

      final totalAmount = renewal.totalAmount ?? renewal.originalPlanValue;
      final paidAmount = renewal.paidAmount ?? 0.0;
      final pendingAmount =
          renewal.pendingAmount ??
          ((totalAmount - paidAmount) > 0 ? (totalAmount - paidAmount) : 0.0);
      final statusLabel = isOverdue
          ? 'Overdue'
          : isPartial
          ? 'Partially Paid'
          : 'Pending';
      final dueText =
          renewal.dueDate != null && renewal.dueDate!.length >= 10
          ? renewal.dueDate!.substring(0, 10)
          : null;

      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: (isOverdue ? Colors.red : Colors.amber).withValues(
                alpha: 0.08,
              ),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    isOverdue
                        ? Remix.error_warning_line
                        : Remix.wallet_3_line,
                    color: accentColor,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${renewal.planName ?? 'Assigned Plan'} • $statusLabel',
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: titleColor,
                        ),
                      ),
                      Text(
                        'Subscription: ${renewal.subscriptionStatus ?? 'PENDING'}',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: subtitleColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total: ₹${totalAmount.toStringAsFixed(0)}',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                      Text(
                        'Paid: ₹${paidAmount.toStringAsFixed(0)}',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF15803D),
                        ),
                      ),
                      Text(
                        'Pending: ₹${pendingAmount.toStringAsFixed(0)}',
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: accentColor,
                        ),
                      ),
                    ],
                  ),
                  if (dueText != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Remix.calendar_line, size: 13, color: accentColor),
                        const SizedBox(width: 4),
                        Text(
                          'Due Date: $dueText',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            color: subtitleColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Remix.bank_card_line, size: 16),
                label: Text(
                  'View Plan & Pay (₹${pendingAmount.toStringAsFixed(0)})',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                onPressed: () {
                  if (onNavigateToPlans != null) {
                    onNavigateToPlans!(1);
                  }
                },
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
