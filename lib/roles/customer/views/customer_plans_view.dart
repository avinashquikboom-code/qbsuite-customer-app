import 'package:quickboom_crm_customer/roles/customer/viewmodels/proposal_viewmodel.dart';
import 'package:quickboom_crm_customer/roles/customer/views/customer_proposals_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:remixicon/remixicon.dart';
import 'package:quickboom_crm_customer/core/theme/app_colors.dart';
import 'package:quickboom_crm_customer/roles/customer/viewmodels/customer_subscription_viewmodel.dart';
import 'package:quickboom_crm_customer/roles/customer/widgets/billing_cycle_toggle.dart';
import 'package:quickboom_crm_customer/roles/customer/widgets/checkout_bottom_sheet.dart';
import 'package:quickboom_crm_customer/roles/customer/widgets/current_plan_card.dart';
import 'package:quickboom_crm_customer/roles/customer/widgets/customer_plan_entry_card.dart';
import 'package:quickboom_crm_customer/roles/customer/models/customer_plan_entry.dart';
import 'package:quickboom_crm_customer/roles/customer/models/customer_plan_model.dart';
import 'package:quickboom_crm_customer/roles/customer/services/customer_document_service.dart';
import 'package:quickboom_crm_customer/roles/customer/widgets/plan_card.dart';
import 'package:quickboom_crm_customer/roles/customer/widgets/pos_proposal_offer_card.dart';
import 'package:quickboom_crm_customer/roles/customer/models/pos_proposal_offer.dart';
import 'package:quickboom_crm_customer/roles/customer/views/custom_plan_builder_view.dart';
import 'package:quickboom_crm_customer/core/services/permission_manager.dart';

class CustomerPlansView extends ConsumerStatefulWidget {
  final void Function(int tabIndex)? onNavigateToTab;
  final VoidCallback? onOpenDrawer;

  const CustomerPlansView({super.key, this.onNavigateToTab, this.onOpenDrawer});

  @override
  ConsumerState<CustomerPlansView> createState() => _CustomerPlansViewState();
}

class _CustomerPlansViewState extends ConsumerState<CustomerPlansView>
    with WidgetsBindingObserver {
  bool _userPickedPlan = false;
  // The proposed (pending) subscription's billing cycle is preselected once,
  // until the customer picks a cycle themselves.
  bool _userPickedCycle = false;
  bool _proposedCyclePreselected = false;
  String? _payingKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        refreshCustomerPlansData(ref);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      refreshCustomerPlansData(ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(permissionManagerProvider);
    final canViewPlans = perms.customerCan('CUSTOMER_PLANS', 'VIEW');

    if (!canViewPlans) {
      return Scaffold(
        backgroundColor: AppColors.scaffoldBg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          automaticallyImplyLeading: Navigator.canPop(context),
          leading: Navigator.canPop(context)
              ? IconButton(
                  icon: const Icon(Remix.arrow_left_line, color: AppColors.textPrimary),
                  onPressed: () => Navigator.of(context).pop(),
                )
              : null,
          title: Text(
            'Subscription Plans',
            style: GoogleFonts.outfit(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Remix.menu_line, color: AppColors.textPrimary),
              tooltip: 'Open Menu',
              onPressed:
                  widget.onOpenDrawer ?? () => Scaffold.of(context).openDrawer(),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Remix.lock_line,
                    size: 40,
                    color: AppColors.error,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Access Denied',
                  style: GoogleFonts.outfit(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'You do not have permission to view Subscription Plans. Please contact your administrator if you need access.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final selectedCycle = ref.watch(selectedBillingCycleProvider);
    final selectedPlanCode = ref.watch(selectedPlanCodeProvider);
    final plansAsync = ref.watch(plansProvider);
    final subAsync = ref.watch(currentSubscriptionProvider);
    final myPlansAsync = ref.watch(customerMyPlansProvider);
    final myPlans = myPlansAsync.asData?.value;
    // Unified list loaded: proposals/POS offers are shown (with Pay Now) inside it.
    final unifiedLoaded = myPlans != null;
    final posOffer = ref.watch(customerPosProposalProvider).asData?.value;
    // Latest unpaid proposal sent from the CRM lead (newest first).
    final latestProposal =
        ref.watch(customerProposalsProvider).asData?.value.firstOrNull;
    final crmProposal = !unifiedLoaded &&
            (posOffer == null || posOffer.isPaid) &&
            latestProposal != null &&
            !latestProposal.alreadyPaid
        ? latestProposal
        : null;
    // An unpaid Admin POS proposal takes priority: preselect its billing cycle once.
    final proposalCycle = posOffer != null && posOffer.payable ? posOffer.billingCycle : null;
    if (!_userPickedCycle && !_proposedCyclePreselected && proposalCycle != null) {
      _proposedCyclePreselected = true;
      if (proposalCycle != selectedCycle) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _userPickedCycle) return;
          ref.read(selectedBillingCycleProvider.notifier).select(proposalCycle);
        });
      }
    }
    final proposedSub = subAsync.asData?.value;
    if (!_userPickedCycle &&
        !_proposedCyclePreselected &&
        proposedSub != null &&
        proposedSub.isPending) {
      _proposedCyclePreselected = true;
      if (proposedSub.billingCycle != selectedCycle) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _userPickedCycle) return;
          ref
              .read(selectedBillingCycleProvider.notifier)
              .select(proposedSub.billingCycle);
        });
      }
    }

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          'Subscription Plans',
          style: GoogleFonts.outfit(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Remix.menu_line, color: AppColors.textPrimary),
            tooltip: 'Open Menu',
            onPressed:
                widget.onOpenDrawer ?? () => Scaffold.of(context).openDrawer(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await refreshCustomerPlansData(ref);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 0. Admin POS proposal for this customer (saved proposal snapshot)
              if (!unifiedLoaded && posOffer != null && !posOffer.isPaid)
                PosProposalOfferCard(
                  offer: posOffer,
                  onContinueToPayment: () => _payPosProposal(posOffer),
                ),

              if (crmProposal != null)
                Card(
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 16),
                  child: ListTile(
                    title: Text(
                      'Proposed for you: ${crmProposal.planName}',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      '₹${crmProposal.agreedPrice.toStringAsFixed(0)} • Tap to view and pay',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const CustomerProposalsView(),
                      ),
                    ),
                  ),
                ),

              // 1. Current Active Plan Banner
              subAsync.when(
                data: (sub) => (sub == null && (unifiedLoaded ? myPlans.isNotEmpty : myPlansAsync.isLoading))
                    // The customer has other plans (pending / partial / proposal): never claim "No Active Subscription".
                    ? const SizedBox.shrink()
                    : CurrentPlanCard(
                  subscription: sub,
                  onManagePlan: () {
                    final plans = plansAsync.asData?.value ?? [];
                    if (plans.isEmpty) return;
                    final targetPlan = sub != null
                        ? plans.firstWhere(
                            (p) => p.id == sub.planId || p.code == sub.planCode,
                            orElse: () => plans.first,
                          )
                        : plans.firstWhere(
                            (p) => p.isRecommended,
                            orElse: () => plans.first,
                          );
                    CheckoutBottomSheet.show(
                      context: context,
                      plan: targetPlan,
                      cycle: sub?.billingCycle ?? selectedCycle,
                      onOrderSuccess: (newOrder) {
                        widget.onNavigateToTab?.call(3);
                      },
                    );
                  },
                  onRenewPlan: () {
                    final plans = plansAsync.asData?.value ?? [];
                    if (plans.isEmpty) return;
                    final matchedPlan = plans.firstWhere(
                      (p) => p.id == sub?.planId || p.code == sub?.planCode,
                      orElse: () => plans.first,
                    );
                    CheckoutBottomSheet.show(
                      context: context,
                      plan: matchedPlan,
                      cycle: sub?.billingCycle ?? selectedCycle,
                      onOrderSuccess: (newOrder) {
                        widget.onNavigateToTab?.call(3); // Go to orders tab
                      },
                    );
                  },
                  onViewOrders: () => widget.onNavigateToTab?.call(3),
                  planEntry: sub == null
                      ? null
                      : myPlans
                            ?.where((e) => e.subscriptionId?.toString() == sub.id)
                            .firstOrNull,
                  onPayNow: sub == null
                      ? null
                      : () async {
                          final own = myPlans
                              ?.where((e) => e.subscriptionId?.toString() == sub.id)
                              .firstOrNull;
                          if (own != null && own.canPayNow) {
                            await _payEntry(own);
                            return;
                          }
                          // POS / proposal priced plans are never re-priced from the catalogue:
                          // nothing due -> no checkout, never charge the plan price again.
                          if (own != null &&
                              (own.source == 'POS' || own.source == 'PROPOSAL')) {
                            _snack(
                              own.balanceAmount <= 0.01
                                  ? 'This plan is fully paid. No payment is due.'
                                  : 'This plan cannot be paid online. Please contact support.',
                            );
                            await refreshCustomerPlansData(ref);
                            return;
                          }
                          final subId = int.tryParse(sub.id);
                          final totalAmt =
                              sub.totalAmount ?? sub.purchasedPrice;
                          final paidAmt = sub.paidAmount ?? 0;
                          final balAmt =
                              sub.pendingAmount ??
                              (totalAmt - paidAmt)
                                  .clamp(0.0, totalAmt)
                                  .toDouble();
                          if (subId != null &&
                              (balAmt > 0.01 || sub.isPending)) {
                            final fallbackEntry = CustomerPlanEntry(
                              key: 'sub-$subId',
                              entryType: 'SUBSCRIPTION',
                              subscriptionId: subId,
                              planId: int.tryParse(sub.planId),
                              planName: sub.planName,
                              features: sub.features,
                              billingCycle: sub.billingCycle.code,
                              source: 'POS',
                              sourceLabel: 'POS',
                              invoiceNo: null,
                              purchaseDate: sub.purchaseDate,
                              totalAmount: totalAmt,
                              paidAmount: paidAmt,
                              balanceAmount: balAmt,
                              paymentStatus: sub.paymentStatus ?? 'PENDING',
                              subscriptionStatus: sub.status.name.toUpperCase(),
                              isActive: sub.status == SubscriptionStatus.active,
                              startDate: sub.startDate,
                              endDate: sub.endDate,
                              nextDueDate: sub.dueDate,
                              nextDueAmount: balAmt,
                              canPayNow: true,
                              canRetryPayment:
                                  (sub.paymentStatus ?? '')
                                      .toUpperCase()
                                      .contains('FAILED'),
                              payActionType: 'BALANCE',
                            );
                            await _payEntry(fallbackEntry);
                            return;
                          }
                          final plans = plansAsync.asData?.value ?? [];
                          if (plans.isEmpty) {
                            _snack('Unable to load plan details for checkout.');
                            return;
                          }
                          final targetPlan = plans.firstWhere(
                            (p) => p.id == sub.planId || p.code == sub.planCode,
                            orElse: () => plans.first,
                          );
                          await CheckoutBottomSheet.show(
                            context: context,
                            plan: targetPlan,
                            cycle: sub.billingCycle,
                            onOrderSuccess: (newOrder) {
                              widget.onNavigateToTab?.call(3);
                            },
                          );
                        },
                ),
                loading: () => const SizedBox(
                  height: 120,
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (err, stack) => Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Remix.error_warning_line,
                            color: AppColors.error,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Unable to load your subscription',
                              style: GoogleFonts.outfit(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Please check your connection and retry.',
                        style: GoogleFonts.outfit(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => refreshCustomerPlansData(ref),
                        icon: const Icon(Remix.refresh_line, size: 15),
                        label: Text(
                          'Retry',
                          style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 8),

              // 1b. Customer-specific plans from every channel (POS, proposals, app)
              if (myPlans != null && myPlans.isNotEmpty) ...[
                Text(
                  'YOUR PLANS',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textSecondary.withValues(alpha: 0.8),
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 10),
                for (final entry in myPlans)
                  CustomerPlanEntryCard(
                    key: ValueKey(entry.key),
                    entry: entry,
                    busy: _payingKey == entry.key,
                    onPay: () => _payEntry(entry),
                    onDownloadReceipt: _downloadReceipt,
                  ),
                const SizedBox(height: 8),
              ] else if (myPlansAsync.hasError && subAsync.asData?.value == null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextButton.icon(
                    onPressed: () => refreshCustomerPlansData(ref),
                    icon: const Icon(Remix.refresh_line, size: 15),
                    label: const Text('Could not load your plans. Tap to retry'),
                  ),
                ),

              // 2. Section Header
              Text(
                'AVAILABLE PLANS',
                style: GoogleFonts.outfit(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textSecondary.withValues(alpha: 0.8),
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Choose a curated plan that fits your business.',
                style: GoogleFonts.outfit(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),

              // Custom Plan / Build Your Own Plan Card (Positioned at red line)
              _buildCustomPlanCard(context),

              const SizedBox(height: 16),

              // 3. Billing Cycle Selector (Monthly | Yearly)
              plansAsync.when(
                skipLoadingOnReload: true,
                data: (plans) {
                  double maxSavings = 0;
                  for (final p in plans) {
                    if (p.yearlySavingsPercentage > maxSavings) {
                      maxSavings = p.yearlySavingsPercentage;
                    }
                  }

                  return BillingCycleToggle(
                    selectedCycle: selectedCycle,
                    maxSavingsPercentage: maxSavings > 0 ? maxSavings : 16.0,
                    onCycleChanged: (cycle) {
                      _userPickedCycle = true;
                      ref
                          .read(selectedBillingCycleProvider.notifier)
                          .select(cycle);
                    },
                  );
                },
                loading: () => BillingCycleToggle(
                  selectedCycle: selectedCycle,
                  onCycleChanged: (cycle) {
                    _userPickedCycle = true;
                    ref
                        .read(selectedBillingCycleProvider.notifier)
                        .select(cycle);
                  },
                ),
                error: (err, stack) => BillingCycleToggle(
                  selectedCycle: selectedCycle,
                  onCycleChanged: (cycle) {
                    _userPickedCycle = true;
                    ref
                        .read(selectedBillingCycleProvider.notifier)
                        .select(cycle);
                  },
                ),
              ),

              const SizedBox(height: 20),

              // 4. Plans List
              plansAsync.when(
                skipLoadingOnReload: true,
                data: (plans) {
                  final uiPlanIds = plans.map((p) => p.id).join(', ');
                  debugPrint(
                    '[PLAN_MOBILE]\nUI planIds: ${uiPlanIds.isNotEmpty ? uiPlanIds : 'NONE'}',
                  );
                  debugPrint(
                    '[PLAN_UI]\nPlans received by widget: ${plans.length}',
                  );
                  for (final p in plans) {
                    debugPrint(
                      '[PLAN_UI]\nPlan ID: ${p.id}\nPlan name: ${p.name}\nMonthly price: ${p.monthlyPrice}\nYearly price: ${p.yearlyPrice}',
                    );
                  }
                  if (plans.isEmpty) {
                    return _buildEmptyState();
                  }

                  final currentSub = subAsync.asData?.value;
                  debugPrint(
                    '[PLAN_UI]\nPlans displayed count: ${plans.length}',
                  );

                  final assignedPlanCode = currentSub == null
                      ? null
                      : plans
                            .where(
                              (p) =>
                                  p.id == currentSub.planId ||
                                  p.code.trim().toUpperCase() ==
                                      currentSub.planCode.trim().toUpperCase(),
                            )
                            .map((p) => p.code)
                            .firstOrNull;

                  // Auto-select the customer's assigned/proposed plan until the user picks another plan
                  final effectiveSelectedCode =
                      (!_userPickedPlan && assignedPlanCode != null)
                      ? assignedPlanCode
                      : plans.any((p) => p.code == selectedPlanCode)
                      ? selectedPlanCode
                      : (assignedPlanCode ??
                            plans
                                .firstWhere(
                                  (p) => p.isRecommended,
                                  orElse: () => plans.first,
                                )
                                .code);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int index = 0; index < plans.length; index++) ...[
                        Builder(
                          builder: (context) {
                            final plan = plans[index];
                            final isCurrentPlan =
                                currentSub != null &&
                                (currentSub.planId == plan.id ||
                                    currentSub.planCode.trim().toUpperCase() ==
                                        plan.code.trim().toUpperCase());
                            final isSelected =
                                effectiveSelectedCode == plan.code;

                            return PlanCard(
                              plan: plan,
                              billingCycle: selectedCycle,
                              isCurrentPlan: isCurrentPlan,
                              isSelected: isSelected,
                              isExpired: currentSub?.isExpired ?? false,
                              isPending: currentSub?.isPending ?? false,
                              isUpcoming: currentSub?.isUpcoming ?? false,
                              onCardTap: () {
                                setState(() => _userPickedPlan = true);
                                ref
                                    .read(selectedPlanCodeProvider.notifier)
                                    .select(plan.code);
                              },
                              onSelectPlan: () {
                                ref
                                    .read(selectedPlanCodeProvider.notifier)
                                    .select(plan.code);
                                CheckoutBottomSheet.show(
                                  context: context,
                                  plan: plan,
                                  cycle: selectedCycle,
                                  onOrderSuccess: (order) {
                                    widget.onNavigateToTab?.call(3); // Orders tab
                                  },
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ],
                  );
                },
                loading: () => _buildLoadingSkeleton(),
                error: (error, _) => _buildErrorState(ref),
              ),

              SizedBox(height: 96.0 + MediaQuery.paddingOf(context).bottom),
            ],
          ),
        ),
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _downloadReceipt(PlanPayment payment) async {
    final id = payment.receiptId;
    if (id == null) return;
    try {
      await ref.read(customerDocumentServiceProvider).downloadReceipt(receiptId: id, openAfterDownload: true);
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Pay Now for any listed plan. Amounts are re-derived and payment verified by the backend.
  Future<void> _payEntry(CustomerPlanEntry entry) async {
    if (_payingKey != null) return;
    try {
      switch (entry.payActionType) {
        case 'POS_PROPOSAL':
          final offer = ref.read(customerPosProposalProvider).asData?.value;
          if (offer == null || !offer.payable) {
            _snack('This proposal is no longer open for payment.');
            break;
          }
          await _payPosProposal(offer, pricing: entry.pricing);
          break;
        case 'LEAD_PROPOSAL':
          final records = ref.read(customerProposalsProvider).asData?.value ?? [];
          final record = records.where((p) => p.id == entry.proposalId).firstOrNull;
          if (record == null || record.alreadyPaid) {
            _snack('This proposal is no longer open for payment.');
            break;
          }
          await CheckoutBottomSheet.show(
            context: context,
            plan: record.toCheckoutPlan(),
            cycle: record.billingCycle,
            proposalId: record.id,
          );
          break;
        case 'BALANCE':
          final cycle = SubscriptionBillingCycle.fromString(entry.billingCycle);
          final checkoutPlan = SubscriptionPlan(
            id: (entry.planId ?? entry.subscriptionId ?? 0).toString(),
            name: entry.planName,
            subtitle: entry.invoiceNo ?? 'Outstanding Balance',
            code: entry.invoiceNo ?? '',
            description: '',
            monthlyPrice: cycle == SubscriptionBillingCycle.monthly
                ? entry.totalAmount
                : 0,
            quarterlyPrice: cycle == SubscriptionBillingCycle.quarterly
                ? entry.totalAmount
                : null,
            halfYearlyPrice: cycle == SubscriptionBillingCycle.halfYearly
                ? entry.totalAmount
                : null,
            yearlyPrice: cycle == SubscriptionBillingCycle.yearly
                ? entry.totalAmount
                : 0,
            features: entry.features,
          );
          await CheckoutBottomSheet.show(
            context: context,
            plan: checkoutPlan,
            cycle: cycle,
            balanceEntry: entry,
          );
          break;
        default:
          _snack('This plan cannot be paid online. Please contact support.');
      }
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _payingKey = null);
      if (mounted) await refreshCustomerPlansData(ref);
    }
  }

  Future<void> _payPosProposal(PosProposalOffer offer, {PlanPricing? pricing}) async {
    final plan = offer.toCheckoutPlan();
    final cycle = offer.billingCycle;
    if (plan == null || cycle == null) return;
    // Saved POS snapshot (original price, discount, tax) - the same figures the backend returns in
    // my-plans `pricing`; used when the payment starts from the proposal card instead of a plan entry.
    final snapshotPricing = pricing ??
        PlanPricing(
          source: 'POS_PROPOSAL',
          originalPrice: offer.originalPrice,
          billingCycle: null,
          discountType: offer.discountAmount > 0 ? offer.discountType : null,
          discountValue: offer.discountAmount > 0 ? offer.discountValue : null,
          discountAmount: offer.discountAmount,
          taxRate: (offer.taxAmount ?? 0) > 0 ? 18 : 0,
          taxAmount: offer.taxAmount ?? 0,
          extraCharges: 0,
          roundOff: 0,
          finalPayable: offer.totalWithTax ?? plan.priceFor(cycle),
          amountPaid: 0,
          outstanding: offer.totalWithTax ?? plan.priceFor(cycle),
        );
    final order = await CheckoutBottomSheet.show(
      context: context,
      plan: plan,
      cycle: cycle,
      posProposalId: offer.proposalId,
      pricing: snapshotPricing,
    );
    if (order != null && mounted) {
      await refreshCustomerPlansData(ref);
    }
  }

  Widget _buildCustomPlanCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Remix.sound_module_fill,
                  color: AppColors.primaryDark,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Build Your Own Plan',
                      style: GoogleFonts.outfit(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                        height: 1.15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Customise your services & quantities',
                      style: GoogleFonts.outfit(
                        fontSize: 10.5,
                        color: AppColors.textSecondary,
                        height: 1.15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1, color: AppColors.borderLight),
          const SizedBox(height: 8),
          Text(
            'Select exact quantities of Reels, Posts, Stories, Influencer Promos, and Ads Management tailored to your goals.',
            style: GoogleFonts.outfit(
              fontSize: 11,
              color: AppColors.textSecondary,
              height: 1.3,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CustomPlanBuilderView(),
                  ),
                );
              },
              icon: const Icon(Remix.add_line, size: 16, color: Colors.white),
              label: Text(
                'Create Custom Plan',
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return Column(
      children: List.generate(
        3,
        (index) => Container(
          height: 320,
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Center(
        child: Column(
          children: [
            const Icon(
              Remix.price_tag_3_line,
              size: 48,
              color: AppColors.textPlaceholder,
            ),
            const SizedBox(height: 12),
            Text(
              'No Plans Available',
              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Please check again later or contact support.',
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Center(
        child: Column(
          children: [
            const Icon(
              Remix.error_warning_line,
              size: 44,
              color: AppColors.error,
            ),
            const SizedBox(height: 12),
            Text(
              'Unable to Load Plans',
              style: GoogleFonts.outfit(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Please check your internet connection.',
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                ref.read(plansProvider.notifier).refresh();
              },
              icon: const Icon(Remix.refresh_line, size: 16),
              label: Text(
                'Retry',
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
