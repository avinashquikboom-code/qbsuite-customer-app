import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:remixicon/remixicon.dart';
import 'package:quickboom_crm_customer/core/theme/app_colors.dart';
import 'package:quickboom_crm_customer/roles/customer/models/pos_proposal_offer.dart';

/// The plan proposed by the QB Suite team (Admin POS proposal), shown above the
/// generic plan list with its saved price, discount, features and quotas.
class PosProposalOfferCard extends StatelessWidget {
  final PosProposalOffer offer;
  final VoidCallback? onContinueToPayment;

  const PosProposalOfferCard({
    super.key,
    required this.offer,
    this.onContinueToPayment,
  });

  String _money(double? value) {
    if (value == null) return 'Unavailable';
    final str = value.round().toString();
    if (str.length <= 3) return '₹$str';
    final lastThree = str.substring(str.length - 3);
    var rest = str.substring(0, str.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    return '₹${parts.join(',')},$lastThree';
  }

  Widget _row(String label, String value, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.outfit(fontSize: 13, color: AppColors.textSecondary),
            ),
          ),
          Text(
            value,
            style: GoogleFonts.outfit(
              fontSize: bold ? 15 : 13,
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              color: color ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        text,
        style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final quotas = <String>[
      if (offer.userLimit != null) '${offer.userLimit} users',
      if (offer.leadLimit != null) '${offer.leadLimit} leads',
      if (offer.storageQuota != null) '${offer.storageQuota} storage',
      if (offer.duration != null) offer.duration!,
    ];
    final paid = offer.isPaid;
    final closed = !offer.payable && !paid;

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: closed ? AppColors.borderMuted : AppColors.primary,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Remix.file_list_3_line, size: 18, color: AppColors.primaryDark),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Your Proposed Plan',
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              Text(
                offer.proposalNumber,
                style: GoogleFonts.outfit(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            offer.planName,
            style: GoogleFonts.outfit(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          if ((offer.planDescription ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              offer.planDescription!,
              style: GoogleFonts.outfit(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (offer.billingCycleLabel != null)
                _chip(offer.billingCycleLabel!, AppColors.primaryLight, AppColors.primaryDark),
              _chip('Proposal: ${offer.status}', AppColors.pillBg, AppColors.textDarkSlate),
              _chip(
                'Payment: ${offer.paymentStatus.replaceAll('_', ' ')}',
                paid ? AppColors.primaryLight : const Color(0xFFFEF3C7),
                paid ? AppColors.primaryDark : const Color(0xFF92400E),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _row('Plan price', _money(offer.originalPrice)),
          if (offer.discountAmount > 0)
            _row(
              'Discount (${offer.discountLabel})',
              '- ${_money(offer.discountAmount)}',
              color: AppColors.primaryDark,
            ),
          _row('Proposal amount', _money(offer.finalPayableAmount), bold: true),
          if (offer.taxAmount != null) _row('GST (18%)', _money(offer.taxAmount)),
          if (offer.totalWithTax != null)
            _row('Total payable', _money(offer.totalWithTax), bold: true, color: AppColors.primaryDark),
          if (quotas.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              quotas.join(' • '),
              style: GoogleFonts.outfit(fontSize: 12, color: AppColors.textDarkSlate),
            ),
          ],
          if (offer.features.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...offer.features.map(
              (f) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Remix.check_line, size: 15, color: AppColors.primaryDark),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        f,
                        style: GoogleFonts.outfit(fontSize: 12.5, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (offer.message != null && !paid) ...[
            const SizedBox(height: 10),
            Text(
              offer.message!,
              style: GoogleFonts.outfit(fontSize: 12, color: const Color(0xFFB45309)),
            ),
          ],
          if (offer.payable && onContinueToPayment != null) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Remix.secure_payment_line, size: 17),
                label: Text(
                  'Continue to Payment',
                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                onPressed: onContinueToPayment,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
