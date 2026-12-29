import '../constants/currencies.dart';

/// Utilities for formatting and parsing currency amounts stored as integer
/// minor units (e.g., grosze / cents: 4250 => 42,50 zł or $42.50).
class MoneyFormatter {
  const MoneyFormatter._();

  /// Upper bound on major units (just under 1 billion) to prevent 64-bit
  /// integer overflow when converting to minor units or aggregating totals.
  static const int kMaxMajorUnits = 999999999;

  static String format(
    int minorUnits,
    CurrencyConfig currency, {
    bool showSign = false,
    bool compactZeroDecimals = false,
  }) {
    final isNegative = minorUnits < 0;
    final absVal = minorUnits.abs();
    final major = absVal ~/ 100;
    final minor = absVal % 100;

    final majorStr = _insertThousands(
      major.toString(),
      currency.thousandsSeparator,
    );
    final numberPart = (compactZeroDecimals && minor == 0)
        ? majorStr
        : '$majorStr${currency.decimalSeparator}${minor.toString().padLeft(2, '0')}';

    final sign = isNegative ? '-' : (showSign && minorUnits > 0 ? '+' : '');
    if (currency.symbolAfter) {
      return '$sign$numberPart ${currency.symbol}';
    }
    return '$sign${currency.symbol}$numberPart';
  }

  static String formatInput(int minorUnits, {String decimalSeparator = '.'}) {
    final absVal = minorUnits.abs();
    final major = absVal ~/ 100;
    final minor = absVal % 100;
    return '$major$decimalSeparator${minor.toString().padLeft(2, '0')}';
  }

  /// Accepts either decimal separator and optional space-separated thousands.
  /// Only combined repayments can exceed the limit for a single purchase.
  static int? parseToMinorUnits(
    String raw, {
    int maxMinorUnits = kMaxMajorUnits * 100 + 99,
  }) {
    final cleaned = raw.trim().replaceAll(',', '.');
    final parts = cleaned.split('.');
    if (parts.length > 2) return null;
    final whole = parts.first;
    final cents = parts.length == 2 ? parts.last : '';
    if (whole.isEmpty && cents.isEmpty) return null;
    if (!RegExp(r'^\d{0,2}$').hasMatch(cents)) return null;

    // Reject typos like "1 2" or "1.2 3" instead of silently joining digits.
    if (whole.isNotEmpty &&
        !RegExp(r'^(?:\d+|\d{1,3}(?:[ \u00a0\u202f]\d{3})+)$')
            .hasMatch(whole)) {
      return null;
    }
    final digits = whole.replaceAll(RegExp(r'[ \u00a0\u202f]'), '');
    final minor = int.tryParse('$digits${cents.padRight(2, '0')}');
    return minor != null && minor <= maxMinorUnits ? minor : null;
  }

  static String _insertThousands(String digits, String sep) {
    if (digits.length <= 3) return digits;
    final buffer = StringBuffer();
    final rem = digits.length % 3;
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (i - rem) % 3 == 0) {
        buffer.write(sep);
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}
