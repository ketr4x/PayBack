import 'package:intl/intl.dart';

import '../constants/currencies.dart';
import 'money_formatter.dart';

class ReminderItemLine {
  const ReminderItemLine({
    required this.purchaseTitle,
    required this.date,
    required this.remainingMinor,
    required this.totalShareMinor,
  });

  final String purchaseTitle;
  final DateTime date;
  final int remainingMinor;
  final int totalShareMinor;
}

class PurchaseShareLine {
  const PurchaseShareLine({
    required this.friendName,
    required this.shareMinor,
    required this.paidMinor,
  });

  final String friendName;
  final int shareMinor;
  final int paidMinor;

  int get remainingMinor => (shareMinor - paidMinor).clamp(0, shareMinor);
  bool get isSettled => remainingMinor == 0;
}

class ReminderFormatter {
  const ReminderFormatter._();

  /// Generates a friendly, clear payback reminder message for one friend.
  static String formatFriendReminder({
    required String friendName,
    required List<ReminderItemLine> unpaidItems,
    required CurrencyConfig currency,
    String? paymentDetails,
  }) {
    final totalRemaining =
        unpaidItems.fold<int>(0, (sum, item) => sum + item.remainingMinor);
    final dateFmt = DateFormat('d MMM');
    final buf = StringBuffer();

    buf.writeln('Hey $friendName! Here is a quick summary of what we split:');
    buf.writeln();
    for (final item in unpaidItems) {
      final dateStr = dateFmt.format(item.date);
      final amt = MoneyFormatter.format(item.remainingMinor, currency);
      final partialNote = item.remainingMinor < item.totalShareMinor
          ? ' (left of ${MoneyFormatter.format(item.totalShareMinor, currency)})'
          : '';
      buf.writeln('• ${item.purchaseTitle} ($dateStr) — $amt$partialNote');
    }
    buf.writeln();
    buf.writeln('Total: ${MoneyFormatter.format(totalRemaining, currency)}');

    final details = paymentDetails?.trim() ?? '';
    if (details.isNotEmpty) {
      buf.writeln();
      buf.writeln('Payment details:');
      buf.writeln(details);
    }

    return buf.toString().trimRight();
  }

  /// Generates a group-chat breakdown for a single group purchase.
  static String formatPurchaseSummary({
    required String purchaseTitle,
    required DateTime date,
    required int totalMinor,
    required int myShareMinor,
    required List<PurchaseShareLine> shares,
    required CurrencyConfig currency,
    String? paymentDetails,
  }) {
    final dateFmt = DateFormat('d MMM yyyy');
    final buf = StringBuffer();

    buf.writeln(
      '$purchaseTitle (${dateFmt.format(date)}) — Total: ${MoneyFormatter.format(totalMinor, currency)}',
    );
    buf.writeln();
    if (myShareMinor > 0) {
      buf.writeln('• Me: ${MoneyFormatter.format(myShareMinor, currency)} (covered)');
    }
    for (final share in shares) {
      final amt = MoneyFormatter.format(share.shareMinor, currency);
      if (share.isSettled) {
        buf.writeln('• ${share.friendName}: $amt ✓ paid');
      } else if (share.paidMinor > 0) {
        final rem = MoneyFormatter.format(share.remainingMinor, currency);
        buf.writeln('• ${share.friendName}: $amt ($rem left)');
      } else {
        buf.writeln('• ${share.friendName}: $amt (unpaid)');
      }
    }

    final details = paymentDetails?.trim() ?? '';
    if (details.isNotEmpty && shares.any((s) => !s.isSettled)) {
      buf.writeln();
      buf.writeln('Send to:');
      buf.writeln(details);
    }

    return buf.toString().trimRight();
  }
}
