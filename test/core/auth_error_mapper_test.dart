import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickboom_crm_customer/core/utils/auth_error_mapper.dart';

void main() {
  test('maps backend error codes and hides technical database messages', () {
    expect(
      AuthErrorMapper.map(statusCode: 401, code: 'INVALID_CREDENTIALS').message,
      'Incorrect email or password. Please try again.',
    );
    expect(
      AuthErrorMapper.map(statusCode: 403, code: 'LEAD_NOT_WON').message,
      'Your account is not eligible for login yet. Please contact our sales team.',
    );
    expect(
      AuthErrorMapper.map(
        statusCode: 400,
        rawMessage: 'Invalid database query parameters',
      ).message,
      "We're experiencing a temporary issue. Please try again shortly.",
    );
    expect(
      AuthErrorMapper.map(
        statusCode: 400,
        code: 'INVALID_OTP',
        rawMessage: 'Invalid OTP',
      ).message,
      'The OTP you entered is incorrect. Please try again.',
    );
    expect(
      AuthErrorMapper.map(
        statusCode: 400,
        code: 'OTP_EXPIRED',
        rawMessage: 'OTP has expired',
      ).message,
      'Your OTP has expired. Please request a new one.',
    );
    expect(
      AuthErrorMapper.map(dioType: DioExceptionType.connectionError).message,
      'Unable to connect. Please check your internet connection.',
    );
  });
}
