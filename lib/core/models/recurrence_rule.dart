import 'dart:convert';

import 'package:things_clone/core/utils/date_utils.dart';

/// How a repeating task generates its next occurrence (authentic Things 3 model).
enum RecurrenceMode {
  /// Repeat on a fixed calendar schedule regardless of completion date.
  regularly,

  /// Repeat N days/weeks/months/years after the task is actually completed.
  afterCompletion,
}

enum RecurrenceFrequency {
  daily,
  weekly,
  monthly,
  yearly,
}

class RecurrenceRule {
  final RecurrenceMode mode;
  final RecurrenceFrequency frequency;
  final int interval;

  /// ISO weekdays 1 (Mon) .. 7 (Sun) for weekly regularly rules.
  final List<int> weekdays;

  /// Optional end date (inclusive).
  final DateTime? endDate;

  const RecurrenceRule({
    required this.mode,
    required this.frequency,
    this.interval = 1,
    this.weekdays = const [],
    this.endDate,
  });

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'frequency': frequency.name,
        'interval': interval,
        'weekdays': weekdays,
        'endDate': endDate?.toIso8601String(),
      };

  String toJsonString() => jsonEncode(toJson());

  static RecurrenceRule? fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return RecurrenceRule(
        mode: RecurrenceMode.values.firstWhere(
          (e) => e.name == map['mode'],
          orElse: () => RecurrenceMode.regularly,
        ),
        frequency: RecurrenceFrequency.values.firstWhere(
          (e) => e.name == map['frequency'],
          orElse: () => RecurrenceFrequency.daily,
        ),
        interval: (map['interval'] as num?)?.toInt().clamp(1, 365) ?? 1,
        weekdays: (map['weekdays'] as List<dynamic>?)
                ?.map((e) => (e as num).toInt())
                .toList() ??
            const [],
        endDate: map['endDate'] != null
            ? DateTime.tryParse(map['endDate'] as String)
            : null,
      );
    } catch (_) {
      return null;
    }
  }

  /// Calculate the next scheduled start date.
  /// Returns null if the next date would exceed [endDate].
  DateTime? nextOccurrence({
    required DateTime? currentStartDate,
    required DateTime completedAt,
  }) {
    final anchor = mode == RecurrenceMode.afterCompletion
        ? ThingsDateUtils.dateOnly(completedAt)
        : ThingsDateUtils.dateOnly(currentStartDate ?? completedAt);

    DateTime candidate;
    switch (frequency) {
      case RecurrenceFrequency.daily:
        candidate = anchor.add(Duration(days: interval));
        break;
      case RecurrenceFrequency.weekly:
        if (mode == RecurrenceMode.regularly && weekdays.isNotEmpty) {
          candidate = _nextWeeklyWeekday(anchor, weekdays, interval);
        } else {
          candidate = anchor.add(Duration(days: 7 * interval));
        }
        break;
      case RecurrenceFrequency.monthly:
        candidate = _addMonths(anchor, interval);
        break;
      case RecurrenceFrequency.yearly:
        candidate = _addYears(anchor, interval);
        break;
    }

    // For regularly mode, ensure the next occurrence is strictly after anchor
    // and if the user completed an overdue repeating task, advance until >= today.
    if (mode == RecurrenceMode.regularly) {
      final today = ThingsDateUtils.today();
      int guard = 0;
      while (candidate.isBefore(today) && guard < 1000) {
        guard++;
        switch (frequency) {
          case RecurrenceFrequency.daily:
            candidate = candidate.add(Duration(days: interval));
            break;
          case RecurrenceFrequency.weekly:
            if (weekdays.isNotEmpty) {
              candidate = _nextWeeklyWeekday(candidate, weekdays, interval);
            } else {
              candidate = candidate.add(Duration(days: 7 * interval));
            }
            break;
          case RecurrenceFrequency.monthly:
            candidate = _addMonths(candidate, interval);
            break;
          case RecurrenceFrequency.yearly:
            candidate = _addYears(candidate, interval);
            break;
        }
      }
    }

    if (endDate != null &&
        candidate.isAfter(ThingsDateUtils.dateOnly(endDate!))) {
      return null;
    }
    return candidate;
  }

  static DateTime _nextWeeklyWeekday(
    DateTime from,
    List<int> weekdays,
    int intervalWeeks,
  ) {
    final sorted = [...weekdays]..sort();
    // Look for a later weekday in the same week first
    for (final wd in sorted) {
      if (wd > from.weekday) {
        return from.add(Duration(days: wd - from.weekday));
      }
    }
    // Otherwise jump to the first selected weekday after `intervalWeeks` weeks
    final mondayOfCurrentWeek = from.subtract(Duration(days: from.weekday - 1));
    final targetMonday =
        mondayOfCurrentWeek.add(Duration(days: 7 * intervalWeeks));
    return targetMonday.add(Duration(days: sorted.first - 1));
  }

  static DateTime _addMonths(DateTime date, int months) {
    final totalMonths = date.year * 12 + (date.month - 1) + months;
    final newYear = totalMonths ~/ 12;
    final newMonth = (totalMonths % 12) + 1;
    final maxDay = DateTime(newYear, newMonth + 1, 0).day;
    return DateTime(newYear, newMonth, date.day.clamp(1, maxDay));
  }

  static DateTime _addYears(DateTime date, int years) {
    final newYear = date.year + years;
    final maxDay = DateTime(newYear, date.month + 1, 0).day;
    return DateTime(newYear, date.month, date.day.clamp(1, maxDay));
  }

  String describe() {
    final unit = switch (frequency) {
      RecurrenceFrequency.daily => '天',
      RecurrenceFrequency.weekly => '周',
      RecurrenceFrequency.monthly => '月',
      RecurrenceFrequency.yearly => '年',
    };
    if (mode == RecurrenceMode.afterCompletion) {
      return '完成后每 $interval $unit';
    }
    if (frequency == RecurrenceFrequency.weekly && weekdays.isNotEmpty) {
      final sorted = [...weekdays]..sort();
      final daysText = sorted.map(ThingsDateUtils.weekdayShortZh).join('、');
      if (interval == 1) return '每周 $daysText';
      return '每 $interval 周 ($daysText)';
    }
    if (interval == 1) {
      return switch (frequency) {
        RecurrenceFrequency.daily => '每天',
        RecurrenceFrequency.weekly => '每周',
        RecurrenceFrequency.monthly => '每月',
        RecurrenceFrequency.yearly => '每年',
      };
    }
    return '每 $interval $unit';
  }
}
