import 'package:intl/intl.dart';

class ThingsDateUtils {
  /// Strip time components to get midnight local date.
  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static DateTime today() => dateOnly(DateTime.now());

  static DateTime tomorrow() => today().add(const Duration(days: 1));

  static bool isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  static bool isToday(DateTime? dt) => isSameDay(dt, today());

  static bool isTomorrow(DateTime? dt) => isSameDay(dt, tomorrow());

  static bool isTodayOrPast(DateTime? dt) {
    if (dt == null) return false;
    return !dateOnly(dt).isAfter(today());
  }

  static bool isPast(DateTime? dt) {
    if (dt == null) return false;
    return dateOnly(dt).isBefore(today());
  }

  static String weekdayShortZh(int weekday) {
    const names = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return names[(weekday - 1).clamp(0, 6)];
  }

  static String formatShortDate(DateTime dt) {
    final t = today();
    final d = dateOnly(dt);
    final diff = d.difference(t).inDays;
    if (diff == 0) return '今天';
    if (diff == 1) return '明天';
    if (diff == -1) return '昨天';
    if (d.year == t.year) {
      return '${d.month}月${d.day}日';
    }
    return '${d.year}/${d.month}/${d.day}';
  }

  static String formatMonthHeader(DateTime dt) {
    final t = today();
    if (dt.year == t.year) {
      return '${dt.month}月';
    }
    return '${dt.year}年${dt.month}月';
  }

  static String formatTime(DateTime dt) {
    return DateFormat('HH:mm').format(dt);
  }

  static String formatDeadlineBadge(DateTime deadline) {
    final t = today();
    final d = dateOnly(deadline);
    final diff = d.difference(t).inDays;
    if (diff < 0) {
      return '已逾期 ${-diff} 天';
    }
    if (diff == 0) {
      return '今天截止';
    }
    if (diff == 1) {
      return '剩余 1 天';
    }
    if (diff <= 14) {
      return '剩余 $diff 天';
    }
    return '${d.month}月${d.day}日 截止';
  }

  static bool isDeadlineUrgent(DateTime deadline) {
    return !dateOnly(deadline).isAfter(today());
  }
}
