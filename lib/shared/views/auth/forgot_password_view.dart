import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:quickboom_crm_customer/core/network/api_client.dart';
import 'package:quickboom_crm_customer/core/network/app_url.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quickboom_crm_customer/core/utils/app_toast.dart';
import 'package:quickboom_crm_customer/core/theme/app_colors.dart';
import 'package:quickboom_crm_customer/core/constants/app_bar_titles.dart';
import 'package:quickboom_crm_customer/shared/widgets/app_app_bar.dart';
import 'package:remixicon/remixicon.dart';

class ForgotPasswordView extends StatefulWidget {
  const ForgotPasswordView({super.key});

  @override
  State<ForgotPasswordView> createState() => _ForgotPasswordViewState();
}

class _ForgotPasswordViewState extends State<ForgotPasswordView> {
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Stages: 'input' → 'otp' → 'password' → 'success'
  String _stage = 'input';
  String? _resetAuthorization;
  String _deliveryMessage =
      'The same code will be sent to your registered email and WhatsApp.';
  String _notificationMessage = 'You can now sign in with your new password.';

  bool _isLoading = false;
  bool _isPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String _normalizedIdentifier() {
    final raw = _emailController.text.trim();
    return raw.contains('@') ? raw.toLowerCase() : raw;
  }

  // ── Email or mobile reset flow ───────────────────────────────────────
  Future<void> _handleEmailReset() async {
    final raw = _emailController.text.trim();
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (raw.isEmpty) {
      AppToast.warning(context, 'Please enter your registered email or mobile number.');
      return;
    }
    if (!raw.contains('@') && digits.length < 10) {
      AppToast.warning(context, 'Please enter a valid email address or 10-digit mobile number.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await ApiClient().post(
        AppUrl.customerPasswordResetRequest,
        data: {'email': _normalizedIdentifier()},
      );
      if (!mounted) return;
      final payload = response.data is Map && response.data['data'] is Map
          ? response.data['data'] as Map
          : response.data is Map
          ? response.data as Map
          : const {};
      final delivery = payload['delivery'];
      if (delivery is Map) {
        final emailStatus = delivery['email'] is Map
            ? delivery['email']['status']
            : null;
        final whatsappStatus = delivery['whatsapp'] is Map
            ? delivery['whatsapp']['status']
            : null;
        _deliveryMessage =
            emailStatus == 'PROVIDER_ACCEPTED' &&
                whatsappStatus == 'PROVIDER_ACCEPTED'
            ? 'The same code was accepted by email and WhatsApp providers.'
            : emailStatus == 'PROVIDER_ACCEPTED' ||
                  whatsappStatus == 'PROVIDER_ACCEPTED'
            ? 'Code delivery was partial. Check both channels; you can resend after 60 seconds.'
            : 'Delivery failed. You can try again after 60 seconds.';
      } else {
        _deliveryMessage =
            'If this account is eligible, the same code will be sent to email and WhatsApp.';
      }
      setState(() {
        _isLoading = false;
        _stage = 'otp';
      });
      AppToast.success(context, _deliveryMessage);
    } on DioException catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.error(context, _apiError(error, 'Could not send reset code.'));
    }
  }

  Future<void> _handleVerifyOtp() async {
    if (!RegExp(r'^\d{6}$').hasMatch(_otpController.text.trim())) {
      AppToast.warning(
        context,
        'Please enter the 6-digit code sent by email and WhatsApp.',
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await ApiClient().post(
        AppUrl.customerPasswordResetVerifyOtp,
        data: {
          'email': _normalizedIdentifier(),
          'otp': _otpController.text.trim(),
        },
      );
      final payload = response.data is Map && response.data['data'] is Map
          ? response.data['data'] as Map
          : response.data as Map;
      final authorization = payload['resetAuthorization']?.toString();
      if (authorization == null || authorization.isEmpty) {
        throw StateError('Server did not authorize password reset.');
      }
      if (!mounted) return;
      setState(() {
        _resetAuthorization = authorization;
        _isLoading = false;
        _stage = 'password';
      });
      return;
    } on DioException catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.error(context, _apiError(error, 'Could not verify reset code.'));
      return;
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.error(
        context,
        error is StateError ? error.message : 'Could not verify reset code.',
      );
      return;
    }
  }

  Future<void> _handleCompleteReset() async {
    final pwd = _newPasswordController.text;
    final confirm = _confirmPasswordController.text;
    if (pwd.length < 6) {
      AppToast.warning(context, 'Password must be at least 6 characters.');
      return;
    }
    if (pwd != confirm) {
      AppToast.error(context, 'Passwords do not match.', title: 'Mismatch');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await ApiClient().post(
        AppUrl.customerPasswordResetComplete,
        data: {
          'email': _normalizedIdentifier(),
          'resetAuthorization': _resetAuthorization,
          'newPassword': pwd,
        },
      );
      if (!mounted) return;
      final payload = response.data is Map && response.data['data'] is Map
          ? response.data['data'] as Map
          : response.data is Map
          ? response.data as Map
          : const {};
      final notifications = payload['notifications'];
      if (notifications is Map) {
        final emailStatus = notifications['email'] is Map
            ? notifications['email']['status']
            : null;
        final whatsappStatus = notifications['whatsapp'] is Map
            ? notifications['whatsapp']['status']
            : null;
        _notificationMessage =
            emailStatus == 'PROVIDER_ACCEPTED' &&
                whatsappStatus == 'PROVIDER_ACCEPTED'
            ? 'Confirmation was accepted by email and WhatsApp providers. You can now sign in.'
            : emailStatus == 'PROVIDER_ACCEPTED' ||
                  whatsappStatus == 'PROVIDER_ACCEPTED'
            ? 'Password updated. Confirmation delivery was partial; you can now sign in.'
            : 'Password updated, but confirmation delivery failed. You can now sign in.';
      }
      setState(() {
        _isLoading = false;
        _stage = 'success';
      });
    } on DioException catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppToast.error(context, _apiError(error, 'Could not reset password.'));
    }
  }

  String _apiError(DioException error, String fallback) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      final message = data['message'];
      return message is List ? message.join(', ') : message.toString();
    }
    return fallback;
  }

  void _resetToInput() {
    setState(() {
      _stage = 'input';
      _resetAuthorization = null;
      _otpController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const AppAppBar(title: AppBarTitles.forgotPassword),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Icon + heading ──────────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Remix.lock_unlock_line,
                  color: AppColors.primary,
                  size: 30,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Reset Your Password',
                style: GoogleFonts.outfit(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _stage == 'otp'
                    ? 'Enter the 6-digit code sent to your registered email and WhatsApp.'
                    : _stage == 'password'
                    ? 'Choose and confirm your new password.'
                    : _stage == 'success'
                    ? 'Your password reset was successful.'
                    : 'Enter your registered email to receive a reset code.',
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 28),

              // ── Body: AnimatedSwitcher across stages ────────────────────
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.05),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _stage == 'success'
                    ? _buildSuccessCard()
                    : _stage == 'otp'
                    ? _buildOtpStage()
                    : _stage == 'password'
                    ? _buildPasswordStage()
                    : _buildInputStage(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════════════
  // STAGE 1: INPUT — Method selector + field
  // ════════════════════════════════════════════════════════════════════
  Widget _buildInputStage() {
    return Column(
      key: const ValueKey('input_stage'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Method toggle ─────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.border.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              _methodTab(
                label: 'Via Email OTP',
                icon: Remix.mail_line,
                isActive: true,
                onTap: () {},
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // ── Input field (switches with AnimatedSwitcher) ──────────────
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOut,
          transitionBuilder: (child, animation) =>
              FadeTransition(opacity: animation, child: child),
          child: _buildEmailField(),
        ),
        const SizedBox(height: 24),

        // ── CTA Button ────────────────────────────────────────────────
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _isLoading ? null : _handleEmailReset,
            icon: _isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(Remix.send_plane_line, size: 18),
            label: Text(
              _isLoading ? 'Sending…' : 'Send Reset Code',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),

        // ── Info note ─────────────────────────────────────────────────
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Remix.information_line,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'The same 6-digit reset code is sent to your registered email and WhatsApp. It expires after 10 minutes.',
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════════════
  // STAGE 2: OTP verification
  // ════════════════════════════════════════════════════════════════════
  Widget _buildOtpStage() {
    return Column(
      key: const ValueKey('otp_stage'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // OTP sent banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(
                Remix.message_2_line,
                color: AppColors.primary,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Reset code requested for ${_emailController.text.trim()}\n$_deliveryMessage',
                  style: GoogleFonts.outfit(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
              GestureDetector(
                onTap: _isLoading ? null : _resetToInput,
                child: Text(
                  'Change',
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // OTP field
        _fieldLabel('OTP Code'),
        const SizedBox(height: 8),
        _styledTextField(
          controller: _otpController,
          hint: '6-digit OTP',
          icon: Remix.shield_check_line,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
        ),
        const SizedBox(height: 20),

        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _isLoading ? null : _handleVerifyOtp,
            icon: _isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Remix.check_double_line, size: 18),
            label: Text(
              _isLoading ? 'Verifying…' : 'Verify Code',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: TextButton.icon(
            onPressed: _isLoading ? null : _handleEmailReset,
            icon: const Icon(Remix.refresh_line, size: 16),
            label: Text(
              'Resend reset code',
              style: GoogleFonts.outfit(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordStage() {
    return Column(
      key: const ValueKey('password_stage'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('New Password'),
        const SizedBox(height: 8),
        _styledTextField(
          controller: _newPasswordController,
          hint: 'Minimum 6 characters',
          icon: Remix.lock_password_line,
          isPassword: true,
          isPasswordVisible: _isPasswordVisible,
          onToggleVisibility: () =>
              setState(() => _isPasswordVisible = !_isPasswordVisible),
        ),
        const SizedBox(height: 16),
        _fieldLabel('Confirm New Password'),
        const SizedBox(height: 8),
        _styledTextField(
          controller: _confirmPasswordController,
          hint: 'Repeat new password',
          icon: Remix.lock_2_line,
          isPassword: true,
          isPasswordVisible: _isConfirmPasswordVisible,
          onToggleVisibility: () => setState(
            () => _isConfirmPasswordVisible = !_isConfirmPasswordVisible,
          ),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _isLoading ? null : _handleCompleteReset,
            icon: _isLoading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Remix.check_double_line, size: 18),
            label: Text(
              _isLoading ? 'Updating…' : 'Set New Password',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════════════
  // STAGE 3: SUCCESS CARD
  // ════════════════════════════════════════════════════════════════════
  Widget _buildSuccessCard() {
    return Column(
      key: const ValueKey('success_stage'),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.primary.withValues(alpha: 0.08),
                AppColors.primary.withValues(alpha: 0.02),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.25),
            ),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: const BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Remix.shield_check_line,
                  color: AppColors.primary,
                  size: 36,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Password Reset!',
                style: GoogleFonts.outfit(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _notificationMessage,
                textAlign: TextAlign.center,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton.icon(
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Remix.arrow_left_line, size: 18),
            label: Text(
              'Back to Sign In',
              style: GoogleFonts.outfit(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════════════
  // HELPERS
  // ════════════════════════════════════════════════════════════════════

  Widget _methodTab({
    required String label,
    required IconData icon,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: isActive ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 6,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: isActive ? AppColors.primary : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.outfit(
                  fontSize: 13,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                  color: isActive ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmailField() {
    return Column(
      key: const ValueKey('email_field'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fieldLabel('Corporate Email Address'),
        const SizedBox(height: 8),
        _styledTextField(
          controller: _emailController,
          hint: 'Enter your registered corporate email',
          icon: Remix.mail_line,
          keyboardType: TextInputType.emailAddress,
        ),
      ],
    );
  }

  Widget _fieldLabel(String label) {
    return Text(
      label,
      style: GoogleFonts.outfit(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: AppColors.textPrimary,
      ),
    );
  }

  Widget _styledTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    bool isPassword = false,
    bool isPasswordVisible = false,
    VoidCallback? onToggleVisibility,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      obscureText: isPassword && !isPasswordVisible,
      style: GoogleFonts.outfit(
        color: AppColors.textPrimary,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.outfit(
          color: AppColors.textSecondary.withValues(alpha: 0.7),
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        prefixIcon: Icon(icon, size: 20, color: AppColors.textSecondary),
        suffixIcon: isPassword
            ? IconButton(
                icon: Icon(
                  isPasswordVisible ? Remix.eye_off_line : Remix.eye_line,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
                onPressed: onToggleVisibility,
              )
            : null,
        fillColor: AppColors.surface,
        filled: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
    );
  }
}
