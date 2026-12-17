import 'package:flutter_test/flutter_test.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/utils/natural_date_parser.dart';
import 'package:things_clone/data/database/app_database.dart';

void main() {
  // Reference: Thursday, 2026-12-17 14:00
  final refNow = DateTime(2026, 12, 17, 14, 0);

  group('NaturalDateParser', () {
    test('parses 明天上午八点 with reminder time 08:00', () {
      final m = NaturalDateParser.parse('明天上午八点 开周会', referenceNow: refNow);
      expect(m, isNotNull);
      expect(m!.scheduleType, ScheduleType.scheduled);
      expect(m.startDate, DateTime(2026, 12, 18));
      expect(m.reminderTime, DateTime(2026, 12, 18, 8, 0));
      expect(m.stripFrom('明天上午八点 开周会'), '开周会');
    });

    test('parses 周日 to nearest Sunday', () {
      final m = NaturalDateParser.parse('周日 去公园', referenceNow: refNow);
      expect(m, isNotNull);
      expect(m!.startDate, DateTime(2026, 12, 20)); // Sunday
      expect(m.reminderTime, isNull);
      expect(m.stripFrom('周日 去公园'), '去公园');
    });

    test('parses 下周三下午3点半', () {
      final m = NaturalDateParser.parse('下周三下午3点半', referenceNow: refNow);
      expect(m, isNotNull);
      expect(m!.startDate, DateTime(2026, 12, 23)); // Next Wednesday
      expect(m.reminderTime, DateTime(2026, 12, 23, 15, 30));
    });

    test('parses 今晚 as today + isEvening', () {
      final m = NaturalDateParser.parse('今晚 看书', referenceNow: refNow);
      expect(m, isNotNull);
      expect(m!.startDate, DateTime(2026, 12, 17));
      expect(m.isEvening, isTrue);
    });

    test('parses relative days and end-of-month', () {
      final m1 = NaturalDateParser.parse('3天后 交报告', referenceNow: refNow);
      expect(m1?.startDate, DateTime(2026, 12, 20));

      final m2 = NaturalDateParser.parse('三天后 交报告', referenceNow: refNow);
      expect(m2?.startDate, DateTime(2026, 12, 20));

      final m3 = NaturalDateParser.parse('月底 交总结', referenceNow: refNow);
      expect(m3?.startDate, DateTime(2026, 12, 31));
    });

    test('parses explicit month/day rolling to next year if past', () {
      final m1 = NaturalDateParser.parse('12月25日 圣诞节', referenceNow: refNow);
      expect(m1?.startDate, DateTime(2026, 12, 25));

      final m2 = NaturalDateParser.parse('1月5号 复查', referenceNow: refNow);
      expect(m2?.startDate, DateTime(2027, 1, 5));
    });

    test('parses 某天 as ScheduleType.someday', () {
      final m = NaturalDateParser.parse('某天 学吉他', referenceNow: refNow);
      expect(m?.scheduleType, ScheduleType.someday);
      expect(m?.stripFrom('某天 学吉他'), '学吉他');
    });

    test('parses 每天早上8点 吃维生素 into daily repeat + reminder', () {
      final m = NaturalDateParser.parse('每天早上8点 吃维生素', referenceNow: refNow);
      expect(m, isNotNull);
      expect(m!.recurrenceRule, isNotNull);
      expect(m.recurrenceRule!.frequency, RecurrenceFrequency.daily);
      expect(m.recurrenceRule!.interval, 1);
      // 08:00 already passed at 14:00 -> starts tomorrow 08:00
      expect(m.startDate, DateTime(2026, 12, 18));
      expect(m.reminderTime, DateTime(2026, 12, 18, 8, 0));
      expect(m.stripFrom('每天早上8点 吃维生素'), '吃维生素');
    });

    test('parses 每周五下午5点 写周报 and 每周一三五 跑步', () {
      final m1 =
          NaturalDateParser.parse('每周五下午5点 写周报', referenceNow: refNow);
      expect(m1?.recurrenceRule?.frequency, RecurrenceFrequency.weekly);
      expect(m1?.recurrenceRule?.weekdays, [DateTime.friday]);
      expect(m1?.startDate, DateTime(2026, 12, 18));
      expect(m1?.reminderTime, DateTime(2026, 12, 18, 17, 0));
      expect(m1?.stripFrom('每周五下午5点 写周报'), '写周报');

      final m2 = NaturalDateParser.parse('每周一三五 跑步', referenceNow: refNow);
      expect(m2?.recurrenceRule?.weekdays, [1, 3, 5]);
      expect(m2?.stripFrom('每周一三五 跑步'), '跑步');
    });

    test('parses 完成后每3天 换床单 as afterCompletion rule', () {
      final m =
          NaturalDateParser.parse('完成后每3天 换床单', referenceNow: refNow);
      expect(m?.recurrenceRule?.mode, RecurrenceMode.afterCompletion);
      expect(m?.recurrenceRule?.frequency, RecurrenceFrequency.daily);
      expect(m?.recurrenceRule?.interval, 3);
      expect(m?.stripFrom('完成后每3天 换床单'), '换床单');
    });
  });
}
