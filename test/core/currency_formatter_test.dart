import 'package:flutter_test/flutter_test.dart';
import 'package:quickboom_crm_customer/core/utils/currency_formatter.dart';

void main() {
  test('formatInr formats Indian rupee amounts accurately', () {
    expect(formatInr(1500), '₹1,500');
    expect(formatInr(11799), '₹11,799');
    expect(formatInr(99999), '₹99,999');
    expect(formatInr(100000), '₹1,00,000');
    expect(formatInr(117999), '₹1,17,999');
    expect(formatInr(5899.5), '₹5,899.50');
    expect(formatInr(11799, includeSymbol: false), '11,799');
  });
}
