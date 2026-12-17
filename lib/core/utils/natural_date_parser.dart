import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/database/app_database.dart';

/// Parsed result from natural Chinese/English date, time, and repeat expressions.
class NaturalDateMatch {
  final ScheduleType scheduleType;
  final DateTime? startDate;
  final bool isEvening;
  final DateTime? reminderTime;
  final RecurrenceRule? recurrenceRule;
  final String matchedText;
  final int startIndex;
  final int endIndex;

  const NaturalDateMatch({
    required this.scheduleType,
    this.startDate,
    this.isEvening = false,
    this.reminderTime,
    this.recurrenceRule,
    required this.matchedText,
    required this.startIndex,
    required this.endIndex,
  });

  /// Returns the input string with the matched date/time/repeat phrase cleanly removed.
  String stripFrom(String source) {
    final before = source.substring(0, startIndex).trimRight();
    final after = source.substring(endIndex).trimLeft();
    if (before.isEmpty) return after;
    if (after.isEmpty) return before;
    return '$before $after';
  }

  String describe() {
    if (scheduleType == ScheduleType.someday) return '某天';
    final parts = <String>[];
    if (recurrenceRule != null) {
      parts.add(recurrenceRule!.describe());
    }
    if (startDate != null) {
      final dateLabel = isEvening && ThingsDateUtils.isToday(startDate)
          ? '今晚'
          : ThingsDateUtils.formatShortDate(startDate!);
      final weekday = ThingsDateUtils.weekdayShortZh(startDate!.weekday);
      final base =
          (dateLabel == '今天' || dateLabel == '明天' || dateLabel == '今晚')
              ? dateLabel
              : '$dateLabel $weekday';
      if (recurrenceRule == null ||
          (recurrenceRule!.frequency != RecurrenceFrequency.daily &&
              recurrenceRule!.weekdays.isEmpty)) {
        parts.add(base);
      }
    }
    if (reminderTime != null) {
      parts.add(ThingsDateUtils.formatTime(reminderTime!));
    }
    return parts.join(' ');
  }
}

/// Offline zero-dependency natural language date, time, and repeat parser for Things 3.
/// Supports phrases like:
/// - "明天上午八点", "周日", "下周三下午3点半", "今晚", "3天后", "三天后", "月底", "12月25日"
/// - "每天早上8点 吃维生素", "每周五下午5点 写周报", "每周一三五 跑步", "每月15号 还信用卡", "完成后每3天 换床单"
class NaturalDateParser {
  static NaturalDateMatch? parse(
    String input, {
    DateTime? referenceNow,
    bool allowRecurrence = true,
  }) {
    if (input.trim().isEmpty) return null;
    final now = referenceNow ?? DateTime.now();
    final today = ThingsDateUtils.dateOnly(now);

    // 1. Check "某天 / someday"
    final somedayMatch =
        RegExp(r'(某天|以后再说|\bsomeday\b)', caseSensitive: false)
            .firstMatch(input);
    if (somedayMatch != null) {
      return NaturalDateMatch(
        scheduleType: ScheduleType.someday,
        matchedText: somedayMatch.group(0)!,
        startIndex: somedayMatch.start,
        endIndex: somedayMatch.end,
      );
    }

    // 2. Check repeating expressions (e.g., "每天早上8点", "每周五下午5点", "完成后每3天")
    final repeatHit = allowRecurrence ? _matchRecurrence(input, today) : null;

    // 3. Match standalone date expression (only if repeatHit didn't already supply a date)
    final dateHit = repeatHit == null ? _matchDate(input, today) : null;

    // 4. Match time expression
    final timeHit = _matchTime(input);

    if (repeatHit == null && dateHit == null && timeHit == null) return null;

    DateTime resolvedDate;
    bool isEvening = false;
    int spanStart;
    int spanEnd;
    RecurrenceRule? rule = repeatHit?.rule;

    if (repeatHit != null) {
      resolvedDate = repeatHit.startDate;
      spanStart = repeatHit.start;
      spanEnd = repeatHit.end;
    } else if (dateHit != null) {
      resolvedDate = dateHit.date;
      isEvening = dateHit.isEvening;
      spanStart = dateHit.start;
      spanEnd = dateHit.end;
    } else {
      final candidateTime = DateTime(
        today.year,
        today.month,
        today.day,
        timeHit!.hour,
        timeHit.minute,
      );
      resolvedDate = candidateTime.isBefore(now)
          ? today.add(const Duration(days: 1))
          : today;
      isEvening = timeHit.isEveningPeriod;
      spanStart = timeHit.start;
      spanEnd = timeHit.end;
    }

    DateTime? reminderTime;
    if (timeHit != null) {
      final hasDateAnchor = repeatHit != null || dateHit != null;
      final gap = !hasDateAnchor
          ? 0
          : (timeHit.start >= spanEnd
              ? timeHit.start - spanEnd
              : (spanStart >= timeHit.end ? spanStart - timeHit.end : 0));
      if (gap <= 3) {
        reminderTime = DateTime(
          resolvedDate.year,
          resolvedDate.month,
          resolvedDate.day,
          timeHit.hour,
          timeHit.minute,
        );
        // If daily repeat starts today and requested time already passed today, advance start to tomorrow
        if (repeatHit != null &&
            repeatHit.rule.frequency == RecurrenceFrequency.daily &&
            ThingsDateUtils.isSameDay(resolvedDate, today) &&
            reminderTime.isBefore(now)) {
          resolvedDate = today.add(const Duration(days: 1));
          reminderTime = DateTime(
            resolvedDate.year,
            resolvedDate.month,
            resolvedDate.day,
            timeHit.hour,
            timeHit.minute,
          );
        }
        if (timeHit.isEveningPeriod &&
            ThingsDateUtils.isSameDay(resolvedDate, today)) {
          isEvening = true;
        }
        spanStart = spanStart < timeHit.start ? spanStart : timeHit.start;
        spanEnd = spanEnd > timeHit.end ? spanEnd : timeHit.end;
      }
    }

    return NaturalDateMatch(
      scheduleType: ScheduleType.scheduled,
      startDate: resolvedDate,
      isEvening: isEvening,
      reminderTime: reminderTime,
      recurrenceRule: rule,
      matchedText: input.substring(spanStart, spanEnd),
      startIndex: spanStart,
      endIndex: spanEnd,
    );
  }

  // -------------------- Recurrence Matching --------------------

  static _RepeatHit? _matchRecurrence(String input, DateTime today) {
    // 1. After completion: "完成后每3天", "完成后每周", "完成后每2个月"
    final afterComp = RegExp(
      r'完成后每(?:隔)?([0-9一二两三四五六七八九十]{1,3})?\s*个?(天|日|周|星期|礼拜|月|年)',
    ).firstMatch(input);
    if (afterComp != null) {
      final interval = afterComp.group(1) != null
          ? (_parseZhOrInt(afterComp.group(1)!) ?? 1).clamp(1, 365)
          : 1;
      final freq = _freqFromZhUnit(afterComp.group(2)!);
      return _RepeatHit(
        rule: RecurrenceRule(
          mode: RecurrenceMode.afterCompletion,
          frequency: freq,
          interval: interval,
        ),
        startDate: today,
        start: afterComp.start,
        end: afterComp.end,
      );
    }

    // 2. Weekly with explicit weekday(s): "每周五", "每周一三五", "每周一、三、五", "每逢周日"
    final weeklyDays = RegExp(
      r'(?:每逢|每)(?:周|星期|礼拜)([一二三四五六日天1-7](?:[、,，和及\s]*[一二三四五六日天1-7])*)',
    ).firstMatch(input);
    if (weeklyDays != null) {
      final rawDays = weeklyDays.group(1)!;
      final weekdays = <int>{};
      for (final ch in rawDays.split('')) {
        final wd = _parseWeekdayToken(ch);
        if (wd != null) weekdays.add(wd);
      }
      if (weekdays.isNotEmpty) {
        final sorted = weekdays.toList()..sort();
        // Pick nearest upcoming weekday from sorted list
        DateTime nearest = today.add(const Duration(days: 7));
        for (final wd in sorted) {
          final delta = (wd - today.weekday + 7) % 7;
          final cand = today.add(Duration(days: delta));
          if (cand.isBefore(nearest)) nearest = cand;
        }
        return _RepeatHit(
          rule: RecurrenceRule(
            mode: RecurrenceMode.regularly,
            frequency: RecurrenceFrequency.weekly,
            interval: 1,
            weekdays: sorted,
          ),
          startDate: nearest,
          start: weeklyDays.start,
          end: weeklyDays.end,
        );
      }
    }

    // 3. Monthly with day-of-month: "每月15号", "每月1日"
    final monthlyDay = RegExp(
      r'每(?:个)?月([0-9一二三四五六七八九十]{1,3})[日号]',
    ).firstMatch(input);
    if (monthlyDay != null) {
      final d = _parseZhOrInt(monthlyDay.group(1)!);
      if (d != null && d >= 1 && d <= 31) {
        var year = today.year;
        var month = today.month;
        var maxDay = DateTime(year, month + 1, 0).day;
        var startDate = DateTime(year, month, d.clamp(1, maxDay));
        if (startDate.isBefore(today)) {
          final nextM = _addMonths(today, 1);
          year = nextM.year;
          month = nextM.month;
          maxDay = DateTime(year, month + 1, 0).day;
          startDate = DateTime(year, month, d.clamp(1, maxDay));
        }
        return _RepeatHit(
          rule: const RecurrenceRule(
            mode: RecurrenceMode.regularly,
            frequency: RecurrenceFrequency.monthly,
            interval: 1,
          ),
          startDate: startDate,
          start: monthlyDay.start,
          end: monthlyDay.end,
        );
      }
    }

    // 4. Yearly with month+day: "每年10月1日", "每年5月20号"
    final yearlyMd = RegExp(
      r'每年([0-9一二三四五六七八九十]{1,3})月([0-9一二三四五六七八九十]{1,3})[日号]?',
    ).firstMatch(input);
    if (yearlyMd != null) {
      final m = _parseZhOrInt(yearlyMd.group(1)!);
      final d = _parseZhOrInt(yearlyMd.group(2)!);
      if (m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        var year = today.year;
        var maxDay = DateTime(year, m + 1, 0).day;
        var startDate = DateTime(year, m, d.clamp(1, maxDay));
        if (startDate.isBefore(today)) {
          year += 1;
          maxDay = DateTime(year, m + 1, 0).day;
          startDate = DateTime(year, m, d.clamp(1, maxDay));
        }
        return _RepeatHit(
          rule: const RecurrenceRule(
            mode: RecurrenceMode.regularly,
            frequency: RecurrenceFrequency.yearly,
            interval: 1,
          ),
          startDate: startDate,
          start: yearlyMd.start,
          end: yearlyMd.end,
        );
      }
    }

    // 5. Generic interval Chinese repeat: "每天", "每日", "每两天", "每3天", "每周", "每月", "每年"
    final genericZh = RegExp(
      r'每(?:隔)?([0-9一二两三四五六七八九十]{1,3})?\s*个?(天|日|周|星期|礼拜|月|年)',
    ).firstMatch(input);
    if (genericZh != null) {
      final interval = genericZh.group(1) != null
          ? (_parseZhOrInt(genericZh.group(1)!) ?? 1).clamp(1, 365)
          : 1;
      final freq = _freqFromZhUnit(genericZh.group(2)!);
      return _RepeatHit(
        rule: RecurrenceRule(
          mode: RecurrenceMode.regularly,
          frequency: freq,
          interval: interval,
        ),
        startDate: today,
        start: genericZh.start,
        end: genericZh.end,
      );
    }

    // 6. English repeat keywords: "every day", "daily", "weekly", "monthly", "yearly"
    final enRepeat = RegExp(
      r'\b(every\s+day|daily|every\s+week|weekly|every\s+month|monthly|every\s+year|yearly)\b',
      caseSensitive: false,
    ).firstMatch(input);
    if (enRepeat != null) {
      final tok = enRepeat.group(1)!.toLowerCase();
      final freq = tok.contains('day') || tok == 'daily'
          ? RecurrenceFrequency.daily
          : (tok.contains('week')
              ? RecurrenceFrequency.weekly
              : (tok.contains('month')
                  ? RecurrenceFrequency.monthly
                  : RecurrenceFrequency.yearly));
      return _RepeatHit(
        rule: RecurrenceRule(
          mode: RecurrenceMode.regularly,
          frequency: freq,
          interval: 1,
        ),
        startDate: today,
        start: enRepeat.start,
        end: enRepeat.end,
      );
    }

    return null;
  }

  static RecurrenceFrequency _freqFromZhUnit(String unit) {
    return switch (unit) {
      '天' || '日' => RecurrenceFrequency.daily,
      '周' || '星期' || '礼拜' => RecurrenceFrequency.weekly,
      '月' => RecurrenceFrequency.monthly,
      '年' => RecurrenceFrequency.yearly,
      _ => RecurrenceFrequency.daily,
    };
  }

  // -------------------- Date Matching --------------------

  static _DateHit? _matchDate(String input, DateTime today) {
    // A. Explicit YYYY-MM-DD / YYYY/MM/DD / YYYY年M月D日
    final fullDate = RegExp(
      r'(20\d{2})\s*[年/\-\.]\s*(\d{1,2})\s*[月/\-\.]\s*(\d{1,2})\s*[日号]?',
    ).firstMatch(input);
    if (fullDate != null) {
      final y = int.parse(fullDate.group(1)!);
      final m = int.parse(fullDate.group(2)!);
      final d = int.parse(fullDate.group(3)!);
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        final maxDay = DateTime(y, m + 1, 0).day;
        return _DateHit(
          date: DateTime(y, m, d.clamp(1, maxDay)),
          start: fullDate.start,
          end: fullDate.end,
        );
      }
    }

    // B. Month + Day: "12月25日", "12月25号", "12/25", "12-25"
    final mdChinese = RegExp(
      r'([0-9一二三四五六七八九十两]{1,3})月([0-9一二三四五六七八九十两]{1,3})[日号]?',
    ).firstMatch(input);
    if (mdChinese != null) {
      final m = _parseZhOrInt(mdChinese.group(1)!);
      final d = _parseZhOrInt(mdChinese.group(2)!);
      if (m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        var year = today.year;
        var maxDay = DateTime(year, m + 1, 0).day;
        var candidate = DateTime(year, m, d.clamp(1, maxDay));
        if (candidate.isBefore(today)) {
          year += 1;
          maxDay = DateTime(year, m + 1, 0).day;
          candidate = DateTime(year, m, d.clamp(1, maxDay));
        }
        return _DateHit(
          date: candidate,
          start: mdChinese.start,
          end: mdChinese.end,
        );
      }
    }

    final mdSlash = RegExp(r'\b(\d{1,2})[/\-](\d{1,2})\b').firstMatch(input);
    if (mdSlash != null) {
      final m = int.parse(mdSlash.group(1)!);
      final d = int.parse(mdSlash.group(2)!);
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
        var year = today.year;
        var maxDay = DateTime(year, m + 1, 0).day;
        var candidate = DateTime(year, m, d.clamp(1, maxDay));
        if (candidate.isBefore(today)) {
          year += 1;
          maxDay = DateTime(year, m + 1, 0).day;
          candidate = DateTime(year, m, d.clamp(1, maxDay));
        }
        return _DateHit(
          date: candidate,
          start: mdSlash.start,
          end: mdSlash.end,
        );
      }
    }

    // C. End of month: "月底", "本月底", "下月底", "下个月底"
    final endOfMonth = RegExp(r'(下个?月底|本月底|月底)').firstMatch(input);
    if (endOfMonth != null) {
      final tok = endOfMonth.group(1)!;
      final target = tok.startsWith('下') ? _addMonths(today, 1) : today;
      final lastDay = DateTime(target.year, target.month + 1, 0);
      return _DateHit(
        date: lastDay,
        start: endOfMonth.start,
        end: endOfMonth.end,
      );
    }

    // D. Relative offsets: "3天后", "三天后", "2周后", "1个月后"
    final relDays = RegExp(r'([0-9一二两三四五六七八九十]{1,3})\s*[天日]后')
        .firstMatch(input);
    if (relDays != null) {
      final n = _parseZhOrInt(relDays.group(1)!);
      if (n != null && n >= 0 && n <= 3650) {
        return _DateHit(
          date: today.add(Duration(days: n)),
          start: relDays.start,
          end: relDays.end,
        );
      }
    }

    final relWeeks =
        RegExp(r'([0-9一二两三四五六七八九十]{1,3})\s*(?:周|星期|礼拜)后')
            .firstMatch(input);
    if (relWeeks != null) {
      final n = _parseZhOrInt(relWeeks.group(1)!);
      if (n != null && n >= 1 && n <= 520) {
        return _DateHit(
          date: today.add(Duration(days: n * 7)),
          start: relWeeks.start,
          end: relWeeks.end,
        );
      }
    }

    final relMonths =
        RegExp(r'([0-9一二两三四五六七八九十]{1,3})\s*个?月后').firstMatch(input);
    if (relMonths != null) {
      final n = _parseZhOrInt(relMonths.group(1)!);
      if (n != null && n >= 1 && n <= 120) {
        return _DateHit(
          date: _addMonths(today, n),
          start: relMonths.start,
          end: relMonths.end,
        );
      }
    }

    // E. Next month + optional day: "下个月15号", "下个月"
    final nextMonth = RegExp(
      r'下个?月(?:([0-9一二三四五六七八九十]{1,3})[日号])?',
    ).firstMatch(input);
    if (nextMonth != null) {
      final base = _addMonths(today, 1);
      final dayStr = nextMonth.group(1);
      final day = dayStr != null ? _parseZhOrInt(dayStr) : base.day;
      final maxDay = DateTime(base.year, base.month + 1, 0).day;
      return _DateHit(
        date: DateTime(base.year, base.month, (day ?? 1).clamp(1, maxDay)),
        start: nextMonth.start,
        end: nextMonth.end,
      );
    }

    // F. Weekdays: "(这|本|下|下下)?(周|星期|礼拜)[一二三四五六日天1-7]" or "(下)?周末"
    final weekdayZh = RegExp(
      r'(下下|下|这|本)?(?:周|星期|礼拜)([一二三四五六日天末1-7])',
    ).firstMatch(input);
    if (weekdayZh != null) {
      final prefix = weekdayZh.group(1);
      final dayToken = weekdayZh.group(2)!;
      final targetWeekday = _parseWeekdayToken(dayToken);
      if (targetWeekday != null) {
        final date = _resolveWeekday(today, targetWeekday, prefix);
        return _DateHit(
          date: date,
          start: weekdayZh.start,
          end: weekdayZh.end,
        );
      }
    }

    // G. "下周" standalone (next Monday)
    final nextWeekStandalone = RegExp(r'下(?:周|星期|礼拜)').firstMatch(input);
    if (nextWeekStandalone != null) {
      final date = _resolveWeekday(today, DateTime.monday, '下');
      return _DateHit(
        date: date,
        start: nextWeekStandalone.start,
        end: nextWeekStandalone.end,
      );
    }

    // H. Today / Tonight / Tomorrow / Day after tomorrow (Chinese)
    final quickZh = RegExp(
      r'(大后天|后天|今晚|今天晚上|明晚|明早|明天|明日|今天|今日)',
    ).firstMatch(input);
    if (quickZh != null) {
      final token = quickZh.group(1)!;
      switch (token) {
        case '今天':
        case '今日':
          return _DateHit(date: today, start: quickZh.start, end: quickZh.end);
        case '今晚':
        case '今天晚上':
          return _DateHit(
            date: today,
            isEvening: true,
            start: quickZh.start,
            end: quickZh.end,
          );
        case '明天':
        case '明日':
        case '明早':
          return _DateHit(
            date: today.add(const Duration(days: 1)),
            start: quickZh.start,
            end: quickZh.end,
          );
        case '明晚':
          return _DateHit(
            date: today.add(const Duration(days: 1)),
            isEvening: true,
            start: quickZh.start,
            end: quickZh.end,
          );
        case '后天':
          return _DateHit(
            date: today.add(const Duration(days: 2)),
            start: quickZh.start,
            end: quickZh.end,
          );
        case '大后天':
          return _DateHit(
            date: today.add(const Duration(days: 3)),
            start: quickZh.start,
            end: quickZh.end,
          );
      }
    }

    // I. Day-of-month only: "25号", "18日"
    final dayOnly = RegExp(r'(\d{1,2})[号日]').firstMatch(input);
    if (dayOnly != null) {
      final d = int.parse(dayOnly.group(1)!);
      if (d >= 1 && d <= 31) {
        var year = today.year;
        var month = today.month;
        var maxDay = DateTime(year, month + 1, 0).day;
        var candidate = DateTime(year, month, d.clamp(1, maxDay));
        if (candidate.isBefore(today)) {
          final nextM = _addMonths(today, 1);
          year = nextM.year;
          month = nextM.month;
          maxDay = DateTime(year, month + 1, 0).day;
          candidate = DateTime(year, month, d.clamp(1, maxDay));
        }
        return _DateHit(
          date: candidate,
          start: dayOnly.start,
          end: dayOnly.end,
        );
      }
    }

    // J. English quick keywords
    final quickEn = RegExp(
      r'\b(tonight|this evening|today|tomorrow|next week)\b',
      caseSensitive: false,
    ).firstMatch(input);
    if (quickEn != null) {
      final token = quickEn.group(1)!.toLowerCase();
      if (token == 'today') {
        return _DateHit(date: today, start: quickEn.start, end: quickEn.end);
      }
      if (token == 'tonight' || token == 'this evening') {
        return _DateHit(
          date: today,
          isEvening: true,
          start: quickEn.start,
          end: quickEn.end,
        );
      }
      if (token == 'tomorrow') {
        return _DateHit(
          date: today.add(const Duration(days: 1)),
          start: quickEn.start,
          end: quickEn.end,
        );
      }
      if (token == 'next week') {
        return _DateHit(
          date: _resolveWeekday(today, DateTime.monday, '下'),
          start: quickEn.start,
          end: quickEn.end,
        );
      }
    }

    final enWeekday = RegExp(
      r'\b(next\s+)?(mon(?:day)?|tue(?:sday)?|wed(?:nesday)?|thu(?:rsday)?|fri(?:day)?|sat(?:urday)?|sun(?:day)?)\b',
      caseSensitive: false,
    ).firstMatch(input);
    if (enWeekday != null) {
      final isNext = enWeekday.group(1) != null;
      final wdStr = enWeekday.group(2)!.substring(0, 3).toLowerCase();
      final wdMap = {
        'mon': DateTime.monday,
        'tue': DateTime.tuesday,
        'wed': DateTime.wednesday,
        'thu': DateTime.thursday,
        'fri': DateTime.friday,
        'sat': DateTime.saturday,
        'sun': DateTime.sunday,
      };
      final wd = wdMap[wdStr];
      if (wd != null) {
        return _DateHit(
          date: _resolveWeekday(today, wd, isNext ? '下' : null),
          start: enWeekday.start,
          end: enWeekday.end,
        );
      }
    }

    return null;
  }

  // -------------------- Time Matching --------------------

  static _TimeHit? _matchTime(String input) {
    final colonMatch = RegExp(
      r'(凌晨|早上|早晨|上午|中午|下午|傍晚|晚上|晚间)?\s*(\d{1,2})[:：](\d{2})\s*(am|pm)?',
      caseSensitive: false,
    ).firstMatch(input);
    if (colonMatch != null) {
      final period = colonMatch.group(1);
      var hour = int.parse(colonMatch.group(2)!);
      final minute = int.parse(colonMatch.group(3)!);
      final ampm = colonMatch.group(4)?.toLowerCase();
      if (hour <= 23 && minute <= 59) {
        hour = _adjustHourForPeriod(hour, period, ampm);
        return _TimeHit(
          hour: hour,
          minute: minute,
          isEveningPeriod: _isEveningPeriod(period, hour),
          start: colonMatch.start,
          end: colonMatch.end,
        );
      }
    }

    final zhClock = RegExp(
      r'(凌晨|早上|早晨|上午|中午|下午|傍晚|晚上|晚间|明早|明晚|今晚)?\s*([0-9一二两三四五六七八九十]{1,3})[点时](?:(半|一刻|三刻|零?[0-9一二三四五六七八九十]{1,3})分?)?',
    ).firstMatch(input);
    if (zhClock != null) {
      final period = zhClock.group(1);
      final rawHour = _parseZhOrInt(zhClock.group(2)!);
      if (rawHour != null && rawHour >= 0 && rawHour <= 24) {
        int minute = 0;
        final minToken = zhClock.group(3);
        if (minToken != null) {
          if (minToken == '半') {
            minute = 30;
          } else if (minToken == '一刻') {
            minute = 15;
          } else if (minToken == '三刻') {
            minute = 45;
          } else {
            final cleanMin = minToken.replaceFirst('零', '');
            minute = _parseZhOrInt(cleanMin) ?? 0;
          }
        }
        if (minute >= 0 && minute <= 59) {
          final hour = _adjustHourForPeriod(rawHour, period, null);
          var start = zhClock.start;
          if (period == '明早' || period == '明晚' || period == '今晚') {
            start += period!.length;
          }
          return _TimeHit(
            hour: hour,
            minute: minute,
            isEveningPeriod: _isEveningPeriod(period, hour),
            start: start,
            end: zhClock.end,
          );
        }
      }
    }

    return null;
  }

  static int _adjustHourForPeriod(int hour, String? period, String? ampm) {
    if (hour == 24) return 0;
    if (ampm == 'pm' && hour < 12) return hour + 12;
    if (ampm == 'am' && hour == 12) return 0;

    if (period != null) {
      if ((period == '下午' ||
              period == '傍晚' ||
              period == '晚上' ||
              period == '晚间' ||
              period == '今晚' ||
              period == '明晚') &&
          hour >= 1 &&
          hour <= 11) {
        return hour + 12;
      }
      if (period == '中午' && hour >= 1 && hour <= 5) {
        return hour + 12;
      }
      if (period == '凌晨' && hour == 12) {
        return 0;
      }
    }
    return hour.clamp(0, 23);
  }

  static bool _isEveningPeriod(String? period, int hour) {
    if (period == '晚上' ||
        period == '晚间' ||
        period == '傍晚' ||
        period == '今晚' ||
        period == '明晚') {
      return true;
    }
    return hour >= 18;
  }

  static int? _parseWeekdayToken(String token) {
    return switch (token) {
      '一' || '1' => DateTime.monday,
      '二' || '2' => DateTime.tuesday,
      '三' || '3' => DateTime.wednesday,
      '四' || '4' => DateTime.thursday,
      '五' || '5' => DateTime.friday,
      '六' || '6' || '末' => DateTime.saturday,
      '日' || '天' || '7' => DateTime.sunday,
      _ => null,
    };
  }

  static DateTime _resolveWeekday(
    DateTime today,
    int targetWeekday,
    String? prefix,
  ) {
    final mondayOfThisWeek =
        today.subtract(Duration(days: today.weekday - DateTime.monday));
    if (prefix == '下') {
      return mondayOfThisWeek.add(Duration(days: 7 + (targetWeekday - 1)));
    }
    if (prefix == '下下') {
      return mondayOfThisWeek.add(Duration(days: 14 + (targetWeekday - 1)));
    }
    if (prefix == '这' || prefix == '本') {
      return mondayOfThisWeek.add(Duration(days: targetWeekday - 1));
    }
    final delta = (targetWeekday - today.weekday + 7) % 7;
    return today.add(Duration(days: delta));
  }

  static DateTime _addMonths(DateTime date, int months) {
    final totalMonths = date.year * 12 + (date.month - 1) + months;
    final newYear = totalMonths ~/ 12;
    final newMonth = (totalMonths % 12) + 1;
    final maxDay = DateTime(newYear, newMonth + 1, 0).day;
    return DateTime(newYear, newMonth, date.day.clamp(1, maxDay));
  }

  static int? _parseZhOrInt(String raw) {
    final asInt = int.tryParse(raw);
    if (asInt != null) return asInt;

    const digits = {
      '零': 0,
      '一': 1,
      '二': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };
    if (raw == '十') return 10;
    if (raw.contains('十')) {
      final parts = raw.split('十');
      final tens = parts[0].isEmpty ? 1 : digits[parts[0]];
      final ones = parts[1].isEmpty ? 0 : digits[parts[1]];
      if (tens == null || ones == null) return null;
      return tens * 10 + ones;
    }
    if (raw.length == 1) return digits[raw];
    return null;
  }
}

class _RepeatHit {
  final RecurrenceRule rule;
  final DateTime startDate;
  final int start;
  final int end;

  const _RepeatHit({
    required this.rule,
    required this.startDate,
    required this.start,
    required this.end,
  });
}

class _DateHit {
  final DateTime date;
  final bool isEvening;
  final int start;
  final int end;

  const _DateHit({
    required this.date,
    this.isEvening = false,
    required this.start,
    required this.end,
  });
}

class _TimeHit {
  final int hour;
  final int minute;
  final bool isEveningPeriod;
  final int start;
  final int end;

  const _TimeHit({
    required this.hour,
    required this.minute,
    required this.isEveningPeriod,
    required this.start,
    required this.end,
  });
}
