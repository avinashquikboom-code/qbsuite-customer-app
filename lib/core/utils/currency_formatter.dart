import 'package:intl/intl.dart';

/// Formats a rupee amount using Indian number grouping (`en_IN`).
/// Whole-rupee values omit `.00`; fractional values preserve 2 decimals (e.g. `₹5,899.50`).
String formatInr(num? amount, {bool includeSymbol = true}) {
  final value = (amount ?? 0).toDouble();
  final safe = value.isFinite ? value : 0.0;
  final isNegative = safe < 0;
  final absVal = safe.abs();
  final hasDecimals = (absVal - absVal.truncateToDouble()).abs() > 0.004;
  final rounded = hasDecimals
      ? double.parse(absVal.toStringAsFixed(2))
      : absVal.roundToDouble();
  final formatter = hasDecimals
      ? NumberFormat('#,##,##0.00', 'en_IN')
      : NumberFormat('#,##,##0', 'en_IN');
  final formatted = formatter.format(rounded);
  final prefix = '${isNegative ? '-' : ''}${includeSymbol ? '₹' : ''}';
  return '$prefix$formatted';
}
