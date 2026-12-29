import 'package:intl/intl.dart';

class DateHelpers {
  const DateHelpers._();

  static DateTime _utcDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static String relativeDayLabel(DateTime date, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final diff = _utcDay(ref).difference(_utcDay(date)).inDays;

    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff > 1 && diff < 7) return '$diff days ago';
    if (diff >= 7 && diff < 14) return '1 week ago';
    if (diff >= 14 && diff < 30) return '${diff ~/ 7} weeks ago';
    if (date.year == ref.year) return DateFormat('d MMM').format(date);
    return DateFormat('d MMM yyyy').format(date);
  }

  static String shortDate(DateTime date) => DateFormat('d MMM yyyy').format(date);

  static String monthShort(DateTime date) => DateFormat('MMM').format(date);

  static String paybackDurationLabel(double avgDays) {
    if (avgDays < 1.0) return '< 1 day';
    final rounded = avgDays.round();
    if (rounded == 1) return '~1 day';
    return '~$rounded days';
  }

  static bool isOverdue(DateTime? dueDate, {DateTime? now}) {
    if (dueDate == null) return false;
    final ref = now ?? DateTime.now();
    return _utcDay(dueDate).isBefore(_utcDay(ref));
  }
}
