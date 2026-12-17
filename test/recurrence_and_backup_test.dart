import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/core/utils/sort_order.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/services/backup_service.dart';
import 'package:things_clone/data/services/notification_service.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/ui/widgets/smart_notes_view.dart';

void main() {
  group('RecurrenceRule', () {
    test('daily regularly advances by interval', () {
      const rule = RecurrenceRule(
        mode: RecurrenceMode.regularly,
        frequency: RecurrenceFrequency.daily,
        interval: 2,
      );
      final today = ThingsDateUtils.today();
      final next = rule.nextOccurrence(
        currentStartDate: today,
        completedAt: today,
      );
      expect(next, today.add(const Duration(days: 2)));
    });

    test('afterCompletion computes from completion date, not start date', () {
      const rule = RecurrenceRule(
        mode: RecurrenceMode.afterCompletion,
        frequency: RecurrenceFrequency.daily,
        interval: 3,
      );
      final oldStart = DateTime(2026, 1, 1);
      final completed = DateTime(2026, 1, 10, 18, 30);
      final next = rule.nextOccurrence(
        currentStartDate: oldStart,
        completedAt: completed,
      );
      expect(next, DateTime(2026, 1, 13));
    });

    test('monthly clamps month-end dates safely', () {
      const rule = RecurrenceRule(
        mode: RecurrenceMode.afterCompletion,
        frequency: RecurrenceFrequency.monthly,
        interval: 1,
      );
      final next = rule.nextOccurrence(
        currentStartDate: DateTime(2026, 1, 31),
        completedAt: DateTime(2026, 1, 31),
      );
      expect(next, DateTime(2026, 2, 28));
    });

    test('JSON roundtrip preserves all fields', () {
      const rule = RecurrenceRule(
        mode: RecurrenceMode.regularly,
        frequency: RecurrenceFrequency.weekly,
        interval: 2,
        weekdays: [1, 3, 5],
      );
      final parsed = RecurrenceRule.fromJsonString(rule.toJsonString());
      expect(parsed, isNotNull);
      expect(parsed!.mode, RecurrenceMode.regularly);
      expect(parsed.frequency, RecurrenceFrequency.weekly);
      expect(parsed.interval, 2);
      expect(parsed.weekdays, [1, 3, 5]);
    });
  });

  group('SortOrderUtils', () {
    test('computes fractional midpoint cleanly', () {
      expect(SortOrderUtils.between(1024, 2048), 1536);
      expect(SortOrderUtils.between(null, 1024), 0);
      expect(SortOrderUtils.between(2048, null), 3072);
    });
  });

  group('Database, Repeat Spawning, and JSON Backup', () {
    late AppDatabase db;
    late TodoActionsController actions;
    late BackupService backup;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      actions = TodoActionsController(
        db: db,
        notifications: NotificationService(),
      );
      backup = BackupService(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('completing a repeating todo spawns next occurrence with checklist',
        () async {
      final today = ThingsDateUtils.today();
      final todoId = await actions.createTodo(
        title: '每日复盘',
        scheduleType: ScheduleType.scheduled,
        startDate: today,
      );
      await actions.addChecklistItem(todoId, '整理收件箱');
      await actions.setTodoRecurrence(
        todoId,
        const RecurrenceRule(
          mode: RecurrenceMode.regularly,
          frequency: RecurrenceFrequency.daily,
          interval: 1,
        ),
      );

      final created = await db.getTodoById(todoId);
      expect(created, isNotNull);

      await actions.toggleTodoComplete(created!);

      final allTodos = await db.select(db.todos).get();
      expect(allTodos.length, 2);

      final active =
          allTodos.where((t) => t.status == ItemStatus.active).single;
      expect(active.title, '每日复盘');
      expect(active.startDate, today.add(const Duration(days: 1)));

      final spawnedChecklist = await db.getChecklistForTodo(active.id);
      expect(spawnedChecklist.length, 1);
      expect(spawnedChecklist.first.title, '整理收件箱');
      expect(spawnedChecklist.first.isCompleted, isFalse);
    });

    test('JSON export and import restores full hierarchy faithfully', () async {
      final areaId = await actions.createArea('个人');
      final projectId =
          await actions.createProject(title: '旅行', areaId: areaId);
      final headingId = await actions.createHeading(projectId, '出发前');
      final tagId = await actions.createTag('重要');
      final todoId = await actions.createTodo(
        title: '买机票',
        projectId: projectId,
        headingId: headingId,
        tagIds: [tagId],
      );
      await actions.addChecklistItem(todoId, '带护照');

      final jsonStr = await backup.exportToJsonString();
      await db.clearAllData();
      expect(await db.hasAnyData(), isFalse);

      final stats =
          await backup.importFromJsonString(jsonStr, replaceExisting: true);
      expect(stats.areas, 1);
      expect(stats.projects, 1);
      expect(stats.todos, 1);

      final restoredTodo = await db.getTodoById(todoId);
      expect(restoredTodo?.title, '买机票');
      expect(restoredTodo?.headingId, headingId);

      final restoredChecklist = await db.getChecklistForTodo(todoId);
      expect(restoredChecklist.single.title, '带护照');

      final restoredTags = await db.getTagIdsForTodo(todoId);
      expect(restoredTags, [tagId]);
    });

    test('cross-section drag helpers update isEvening and headingId cleanly',
        () async {
      final projectId = await actions.createProject(title: '开发');
      final h1 = await actions.createHeading(projectId, '后端');
      final h2 = await actions.createHeading(projectId, '前端');
      final todoId = await actions.createTodo(
        title: '接口联调',
        projectId: projectId,
        headingId: h1,
        scheduleType: ScheduleType.scheduled,
        startDate: ThingsDateUtils.today(),
      );

      // Drag from Today daytime -> This Evening
      await actions.moveTodoWithinToday(
        todoId,
        isEvening: true,
        newSortOrder: 512.0,
      );
      var updated = await db.getTodoById(todoId);
      expect(updated?.isEvening, isTrue);
      expect(updated?.sortOrder, 512.0);

      // Drag from Heading 1 -> Heading 2
      await actions.moveTodoWithinProject(
        todoId,
        headingId: h2,
        newSortOrder: 256.0,
      );
      updated = await db.getTodoById(todoId);
      expect(updated?.headingId, h2);
      expect(updated?.sortOrder, 256.0);
    });
  });

  group('SmartNotesView syntax detection', () {
    test('detects URLs, phones, emails, and lightweight markdown', () {
      expect(SmartNotesView.hasRichSyntax('看下 https://flutter.dev'), isTrue);
      expect(SmartNotesView.hasRichSyntax('联系 13812345678'), isTrue);
      expect(SmartNotesView.hasRichSyntax('**重点** 和 `flutter test`'), isTrue);
      expect(SmartNotesView.hasRichSyntax('- 第一条'), isTrue);
      expect(SmartNotesView.hasRichSyntax('普通纯文本备注'), isFalse);
    });
  });
}
