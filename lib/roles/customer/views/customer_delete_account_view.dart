import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remixicon/remixicon.dart';
import 'package:quickboom_crm_customer/core/network/api_client.dart';
import 'package:quickboom_crm_customer/core/network/app_url.dart';
import 'package:quickboom_crm_customer/core/theme/app_colors.dart';
import 'package:quickboom_crm_customer/core/utils/app_toast.dart';

/// Latest account-deletion request of the signed-in customer (null = none).
/// The customer identity is never sent: the backend derives it from the JWT.
class AccountDeletionRequestInfo {
  final int id;
  final String status;
  final String? reason;
  final String? rejectionReason;
  final DateTime? requestedAt;
  final bool canCancel;

  const AccountDeletionRequestInfo({
    required this.id,
    required this.status,
    this.reason,
    this.rejectionReason,
    this.requestedAt,
    this.canCancel = false,
  });

  bool get isOpen =>
      status == 'PENDING' ||
      status == 'APPROVED' ||
      status == 'PROCESSING' ||
      status == 'FAILED';

  String get label {
    switch (status) {
      case 'PENDING':
        return 'Pending Approval';
      case 'APPROVED':
      case 'PROCESSING':
      case 'FAILED':
        return 'Approved – Deleting';
      case 'REJECTED':
        return 'Rejected';
      case 'CANCELLED':
        return 'Cancelled';
      case 'COMPLETED':
        return 'Completed';
      default:
        return status;
    }
  }

  factory AccountDeletionRequestInfo.fromJson(Map<String, dynamic> j) =>
      AccountDeletionRequestInfo(
        id: (j['id'] as num).toInt(),
        status: j['status']?.toString() ?? 'PENDING',
        reason: j['reason']?.toString(),
        rejectionReason: j['rejectionReason']?.toString(),
        requestedAt: DateTime.tryParse(j['requestedAt']?.toString() ?? ''),
        canCancel: j['canCancel'] == true,
      );
}

const String kAccountDeletionConfirmation =
    'I understand that my account deletion request will be reviewed by the administrator. If approved, my account and associated services will be permanently deleted according to the applicable data-retention policy.';

String _errorMessage(Object error, String fallback) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      final m = data['message'];
      return m is List ? m.join('\n') : m.toString();
    }
  }
  return fallback;
}

/// Refetched every time Settings / this screen is opened, so state is never stale.
final accountDeletionStatusProvider =
    FutureProvider.autoDispose<AccountDeletionRequestInfo?>((ref) async {
      final res = await ref.read(apiClientProvider).get(
        AppUrl.accountDeletionStatus,
      );
      final body = res.data;
      final data = body is Map ? body['data'] : null;
      final request = data is Map ? data['request'] : null;
      if (request is Map) {
        return AccountDeletionRequestInfo.fromJson(
          Map<String, dynamic>.from(request),
        );
      }
      return null;
    });

class CustomerDeleteAccountView extends ConsumerStatefulWidget {
  const CustomerDeleteAccountView({super.key});

  @override
  ConsumerState<CustomerDeleteAccountView> createState() =>
      _CustomerDeleteAccountViewState();
}

class _CustomerDeleteAccountViewState
    extends ConsumerState<CustomerDeleteAccountView> {
  final _reason = TextEditingController();
  bool _confirmed = false;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_confirmed || _busy) return;
    setState(() => _busy = true);
    try {
      final res = await ref.read(apiClientProvider).post(
        AppUrl.accountDeletionRequest,
        data: {
          'confirmed': true,
          if (_reason.text.trim().isNotEmpty) 'reason': _reason.text.trim(),
        },
      );
      if (!mounted) return;
      final body = res.data;
      final data = body is Map ? body['data'] : null;
      final request = data is Map ? data['request'] : null;
      if (request is! Map || request['id'] == null) {
        AppToast.error(context, 'Request could not be confirmed by server. Please try again.');
        return;
      }
      ref.invalidate(accountDeletionStatusProvider);
      AppToast.success(
        context,
        'Request submitted. It is now pending administrator approval.',
      );
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, _errorMessage(e, 'Unable to submit the request.'));
      // A 409 means a request already exists: refresh to show its status.
      ref.invalidate(accountDeletionStatusProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Cancel deletion request?',
          style: GoogleFonts.outfit(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Your account will stay active and no deletion will happen.',
          style: GoogleFonts.outfit(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep request'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).delete(AppUrl.accountDeletionRequest);
      if (!mounted) return;
      ref.invalidate(accountDeletionStatusProvider);
      AppToast.success(context, 'Deletion request cancelled.');
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, _errorMessage(e, 'Unable to cancel the request.'));
      ref.invalidate(accountDeletionStatusProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(accountDeletionStatusProvider);
    return Scaffold(
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
        title: Text(
          'Delete Account',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        child: status.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _errorMessage(e, 'Unable to load request status.'),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () =>
                        ref.invalidate(accountDeletionStatusProvider),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
          data: (info) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (info != null && info.status != 'CANCELLED') _statusCard(info),
              if (info == null || !info.isOpen) _requestForm(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusCard(AccountDeletionRequestInfo info) {
    final rejected = info.status == 'REJECTED';
    final color = rejected ? AppColors.error : const Color(0xFFD97706);
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Remix.time_line, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                'Request status: ${info.label}',
                style: GoogleFonts.outfit(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            info.status == 'PENDING'
                ? 'Your request is waiting for administrator review. Your account stays fully usable until it is approved.'
                : rejected
                ? 'Your request was rejected${info.rejectionReason != null ? ': ${info.rejectionReason}' : '.'} You may submit a new request.'
                : 'Your request was approved and your account is being deleted.',
            style: GoogleFonts.outfit(
              fontSize: 13.5,
              color: AppColors.textSecondary,
            ),
          ),
          if (info.canCancel) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy ? null : _cancel,
              child: const Text('Cancel request'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _requestForm() {
    Widget bullet(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Icon(Icons.circle, size: 6, color: AppColors.error),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              t,
              style: GoogleFonts.outfit(
                fontSize: 13.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFEE2E2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Remix.delete_bin_6_line, color: AppColors.error),
                  const SizedBox(width: 8),
                  Text(
                    'Permanent deletion',
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: AppColors.error,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              bullet('Deleting your account requires administrator approval.'),
              bullet(
                'After approval your subscriptions, scheduled work and associated services will be cancelled or removed.',
              ),
              bullet('Permanent deletion cannot be reversed.'),
              bullet(
                'Payment and invoice records required by law are retained in anonymized form.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Reason (optional)',
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _reason,
          maxLines: 3,
          maxLength: 1000,
          decoration: InputDecoration(
            hintText: 'Tell us why you are leaving',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.borderLight),
            ),
          ),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: _confirmed,
          onChanged: _busy ? null : (v) => setState(() => _confirmed = v == true),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          activeColor: AppColors.error,
          title: Text(
            kAccountDeletionConfirmation,
            style: GoogleFonts.outfit(
              fontSize: 13,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: (_confirmed && !_busy) ? _submit : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Remix.delete_bin_6_line, size: 18),
            label: Text(
              'Submit deletion request',
              style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
