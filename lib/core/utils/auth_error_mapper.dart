import 'package:dio/dio.dart';

class MappedAuthError {
  final String title;
  final String message;

  const MappedAuthError({required this.title, required this.message});
}

/// Centralized authentication error mapper so database, Prisma, SQL, or raw Dio
/// exceptions are never shown directly to customers.
class AuthErrorMapper {
  static bool _looksTechnical(String msg) {
    final lower = msg.toLowerCase();
    return lower.contains('prisma') ||
        lower.contains('database query') ||
        lower.contains('sql') ||
        lower.contains('dioexception') ||
        lower.contains('socketexception') ||
        lower.contains('xmlhttprequest') ||
        lower.contains('stacktrace');
  }

  static MappedAuthError map({
    int? statusCode,
    String? code,
    String? rawMessage,
    DioExceptionType? dioType,
    bool isCustomer = true,
    bool usesPassword = true,
  }) {
    final upperCode = (code ?? '').trim().toUpperCase();
    final msg = (rawMessage ?? '').trim();
    final lowerMsg = msg.toLowerCase();

    if (upperCode == 'LEAD_NOT_WON') {
      return const MappedAuthError(
        title: 'Account Not Eligible',
        message: 'Your account is not eligible for login yet. Please contact our sales team.',
      );
    }
    if (upperCode == 'PASSWORD_NOT_SET') {
      return MappedAuthError(
        title: 'Set Up Your Password',
        message: msg.isNotEmpty && !_looksTechnical(msg)
            ? msg
            : 'Your password has not been set up yet. Use Forgot Password to create it.',
      );
    }
    if (upperCode == 'INVALID_CREDENTIALS') {
      return MappedAuthError(
        title: 'Login Failed',
        message: isCustomer
            ? 'Incorrect email or password. Please try again.'
            : 'Invalid credentials. Please try again.',
      );
    }
    if (upperCode == 'USER_NOT_FOUND' || upperCode == 'ACCOUNT_NOT_FOUND') {
      return const MappedAuthError(
        title: 'Account Not Found',
        message: 'No account found with these details. Please check and try again.',
      );
    }
    if (upperCode == 'ACCOUNT_DEACTIVATED' ||
        upperCode == 'ACCOUNT_DISABLED' ||
        upperCode == 'CUSTOMER_ACCOUNT_DELETED' ||
        upperCode == 'WORKSPACE_SUSPENDED') {
      return MappedAuthError(
        title: upperCode == 'WORKSPACE_SUSPENDED' ? 'Workspace Suspended' : 'Account Not Activated',
        message: msg.isNotEmpty && !_looksTechnical(msg)
            ? msg
            : 'Your account is not activated yet. Please contact our team for assistance.',
      );
    }
    if (upperCode == 'INVALID_OTP' || lowerMsg.contains('incorrect otp') || lowerMsg.contains('invalid otp')) {
      return const MappedAuthError(
        title: 'Invalid OTP',
        message: 'The OTP you entered is incorrect. Please try again.',
      );
    }
    if (upperCode == 'OTP_EXPIRED' || lowerMsg.contains('otp has expired') || lowerMsg.contains('expired otp')) {
      return const MappedAuthError(
        title: 'OTP Expired',
        message: 'Your OTP has expired. Please request a new one.',
      );
    }
    if (upperCode == 'INTERNAL_SERVER_ERROR' || _looksTechnical(msg)) {
      return const MappedAuthError(
        title: 'Temporary Issue',
        message: "We're experiencing a temporary issue. Please try again shortly.",
      );
    }

    if (dioType == DioExceptionType.connectionError ||
        dioType == DioExceptionType.connectionTimeout ||
        dioType == DioExceptionType.receiveTimeout ||
        dioType == DioExceptionType.sendTimeout) {
      return const MappedAuthError(
        title: 'Connection Error',
        message: 'Unable to connect. Please check your internet connection.',
      );
    }

    if (statusCode == 401) {
      if (msg.isNotEmpty && lowerMsg != 'invalid credentials' && !_looksTechnical(msg)) {
        return MappedAuthError(title: 'Login Failed', message: msg);
      }
      return MappedAuthError(
        title: 'Login Failed',
        message: usesPassword
            ? 'Incorrect email or password. Please try again.'
            : 'The OTP you entered is incorrect. Please try again.',
      );
    }
    if (statusCode == 404) {
      return const MappedAuthError(
        title: 'Account Not Found',
        message: 'No account found with these details. Please check and try again.',
      );
    }
    if (statusCode == 429) {
      return const MappedAuthError(
        title: 'Too Many Requests',
        message: 'Too many requests. Please wait a moment and try again.',
      );
    }
    if (statusCode != null && statusCode >= 500) {
      return const MappedAuthError(
        title: 'Temporary Issue',
        message: "We're experiencing a temporary issue. Please try again shortly.",
      );
    }

    if (msg.isNotEmpty && !_looksTechnical(msg)) {
      return MappedAuthError(title: 'Login Failed', message: msg);
    }

    return const MappedAuthError(
      title: 'Login Failed',
      message: 'Something went wrong. Please try again.',
    );
  }
}
