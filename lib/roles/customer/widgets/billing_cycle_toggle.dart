import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:remixicon/remixicon.dart';
import 'package:quickboom_crm_customer/core/theme/app_colors.dart';
import 'package:quickboom_crm_customer/roles/customer/models/customer_plan_model.dart';

class BillingCycleToggle extends StatelessWidget {
  final SubscriptionBillingCycle selectedCycle;
  final ValueChanged<SubscriptionBillingCycle> onCycleChanged;
  final double? maxSavingsPercentage;
  final List<SubscriptionBillingCycle> availableCycles;

  const BillingCycleToggle({
    super.key,
    required this.selectedCycle,
    required this.onCycleChanged,
    this.maxSavingsPercentage,
    this.availableCycles = SubscriptionBillingCycle.values,
  });

  @override
  Widget build(BuildContext context) {
    final cycles = availableCycles.isEmpty
        ? SubscriptionBillingCycle.values
        : availableCycles;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.pillBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < cycles.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: _buildTab(cycles[i])),
                if (i + 1 < cycles.length) ...[
                  const SizedBox(width: 4),
                  Expanded(child: _buildTab(cycles[i + 1])),
                ] else
                  const Spacer(),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTab(SubscriptionBillingCycle cycle) {
    final isSelected = selectedCycle == cycle;
    final showSavingsBadge = cycle == SubscriptionBillingCycle.yearly &&
        maxSavingsPercentage != null &&
        maxSavingsPercentage! > 0;

    return GestureDetector(
      onTap: () => onCycleChanged(cycle),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : [],
        ),
        child: Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _iconFor(cycle),
                size: 15,
                color:
                    isSelected ? AppColors.primaryDark : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cycle.label,
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.w600,
                        color: isSelected
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${cycle.durationMonths} ${cycle.durationMonths == 1 ? 'Month' : 'Months'}',
                      style: GoogleFonts.outfit(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (showSavingsBadge) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primary, AppColors.primaryDark],
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'SAVE ${maxSavingsPercentage!.toStringAsFixed(0)}%',
                    style: GoogleFonts.outfit(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconFor(SubscriptionBillingCycle cycle) {
    switch (cycle) {
      case SubscriptionBillingCycle.monthly:
        return Remix.calendar_line;
      case SubscriptionBillingCycle.quarterly:
        return Remix.calendar_2_line;
      case SubscriptionBillingCycle.halfYearly:
        return Remix.calendar_event_line;
      case SubscriptionBillingCycle.yearly:
        return Remix.calendar_check_line;
    }
  }
}
