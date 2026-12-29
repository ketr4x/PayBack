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

    final majorStr = _insertThousands(major.toString(), currency.thousandsSeparator);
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

  /// Parses user-entered currency strings like "42.50", "42,5", "1 200,99", "42"
  /// into integer minor units (e.g., 4250). Returns null if invalid, negative,
  /// or exceeding [kMaxMajorUnits].
  static int? parseToMinorUnits(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(' ', '')
        .replaceAll('\u00A0', '')
        .replaceAll(',', '.');
    if (cleaned.isEmpty) return null;
    final match = RegExp(r'^\d+(\.\d{0,2})?$').firstMatch(cleaned);
    if (match == null) return null;
    final parts = cleaned.split('.');
    final majorDigits = parts[0].replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (majorDigits.length > 9) return null;
    final major = int.tryParse(majorDigits);
    if (major == null || major > kMaxMajorUnits) return null;
    var minor = 0;
    if (parts.length == 2 && parts[1].isNotEmpty) {
      final padded = parts[1].padRight(2, '0');
      minor = int.tryParse(padded) ?? 0;
    }
    return major * 100 + minor;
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
