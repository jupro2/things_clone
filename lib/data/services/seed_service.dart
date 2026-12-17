import 'package:drift/drift.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:uuid/uuid.dart';

/// Seeds authentic Things 3-style onboarding data on first launch so the app
/// immediately showcases Inbox, Today, This Evening, Upcoming, Someday, Areas, Projects, Headings, and Checklists.
class SeedService {
  final AppDatabase db;
  static const _uuid = Uuid();

  SeedService(this.db);

  Future<void> seedIfEmpty() async {
    if (await db.hasAnyData()) return;
    await seedSampleData();
  }

  Future<void> seedSampleData() async {
    final now = DateTime.now();
    final today = ThingsDateUtils.today();

    final areaPersonalId = _uuid.v4();
    final areaWorkId = _uuid.v4();

    final projectWelcomeId = _uuid.v4();
    final projectTripId = _uuid.v4();
    final projectQ1Id = _uuid.v4();

    final headingBasicsId = _uuid.v4();
    final headingProId = _uuid.v4();

    final tagImportantId = _uuid.v4();
    final tagHomeId = _uuid.v4();
    final tagQuickId = _uuid.v4();

    await db.transaction(() async {
      // Tags
      await db.upsertTag(TagsCompanion.insert(
        id: tagImportantId,
        name: '重要',
        sortOrder: const Value(1024),
        createdAt: now,
        updatedAt: now,
      ));
      await db.upsertTag(TagsCompanion.insert(
        id: tagHomeId,
        name: '在家',
        sortOrder: const Value(2048),
        createdAt: now,
        updatedAt: now,
      ));
      await db.upsertTag(TagsCompanion.insert(
        id: tagQuickId,
        name: '5分钟',
        sortOrder: const Value(3072),
        createdAt: now,
        updatedAt: now,
      ));

      // Areas
      await db.upsertArea(AreasCompanion.insert(
        id: areaPersonalId,
        title: '个人生活',
        sortOrder: const Value(1024),
        createdAt: now,
        updatedAt: now,
      ));
      await db.upsertArea(AreasCompanion.insert(
        id: areaWorkId,
        title: '工作与学习',
        sortOrder: const Value(2048),
        createdAt: now,
        updatedAt: now,
      ));

      // Standalone Welcome Project (like Things 3's "Meet Things")
      await db.upsertProject(ProjectsCompanion.insert(
        id: projectWelcomeId,
        title: '认识 Things',
        notes: const Value('欢迎使用本地版 Things！点击任意待办即可原地展开编辑笔记、子清单、时间与标签。'),
        scheduleType: const Value(ScheduleType.anytime),
        sortOrder: const Value(1024),
        createdAt: now,
        updatedAt: now,
      ));

      // Projects inside Areas
      await db.upsertProject(ProjectsCompanion.insert(
        id: projectTripId,
        areaId: Value(areaPersonalId),
        title: '周末短途旅行',
        notes: const Value('准备轻装出行的物品和行程安排'),
        scheduleType: const Value(ScheduleType.anytime),
        deadline: Value(today.add(const Duration(days: 10))),
        sortOrder: const Value(2048),
        createdAt: now,
        updatedAt: now,
      ));

      await db.upsertProject(ProjectsCompanion.insert(
        id: projectQ1Id,
        areaId: Value(areaWorkId),
        title: '核心项目迭代',
        notes: const Value('按阶段拆分的研发与评审任务'),
        scheduleType: const Value(ScheduleType.anytime),
        deadline: Value(today.add(const Duration(days: 5))),
        sortOrder: const Value(3072),
        createdAt: now,
        updatedAt: now,
      ));

      // Headings inside "认识 Things"
      await db.upsertHeading(HeadingsCompanion.insert(
        id: headingBasicsId,
        projectId: projectWelcomeId,
        title: '基础操作',
        sortOrder: const Value(1024),
        createdAt: now,
        updatedAt: now,
      ));
      await db.upsertHeading(HeadingsCompanion.insert(
        id: headingProId,
        projectId: projectWelcomeId,
        title: '进阶技巧',
        sortOrder: const Value(2048),
        createdAt: now,
        updatedAt: now,
      ));

      // Inbox sample
      final inboxTodoId = _uuid.v4();
      await db.upsertTodo(TodosCompanion.insert(
        id: inboxTodoId,
        title: '把脑海里的临时想法先丢进收件箱',
        notes: const Value('稍后再统一决定时间（When）或归类到具体项目。'),
        scheduleType: const Value(ScheduleType.inbox),
        sortOrder: const Value(1024),
        createdAt: now,
        updatedAt: now,
      ));

      // Today sample tasks
      final todayTodo1 = _uuid.v4();
      await db.upsertTodo(TodosCompanion.insert(
        id: todayTodo1,
        projectId: Value(projectWelcomeId),
        headingId: Value(headingBasicsId),
        title: '点击这条待办，体验卡片原地展开编辑',
        notes: const Value('你可以直接在这里修改笔记、添加子清单、设置开始时间、截止日期和重复规则。'),
        scheduleType: const Value(ScheduleType.scheduled),
        startDate: Value(today),
        deadline: Value(today.add(const Duration(days: 2))),
        sortOrder: const Value(1024),
        createdAt: now,
        updatedAt: now,
      ));
      await db.setTodoTags(todayTodo1, [tagImportantId]);

      // Checklist items for todayTodo1
      await db.upsertChecklistItem(ChecklistItemsCompanion.insert(
        id: _uuid.v4(),
        todoId: todayTodo1,
        title: '勾选这条子清单试试',
        sortOrder: const Value(1024),
        createdAt: now,
        updatedAt: now,
      ));
      await db.upsertChecklistItem(ChecklistItemsCompanion.insert(
        id: _uuid.v4(),
        todoId: todayTodo1,
        title: '点下方日历图标调整「何时」或「截止日期」',
        sortOrder: const Value(2048),
        createdAt: now,
        updatedAt: now,
      ));

      // Today repeating task
      final todayRepeatId = _uuid.v4();
      const dailyRule = RecurrenceRule(
        mode: RecurrenceMode.regularly,
        frequency: RecurrenceFrequency.daily,
        interval: 1,
      );
      await db.upsertTodo(TodosCompanion.insert(
        id: todayRepeatId,
        areaId: Value(areaPersonalId),
        title: '每日复盘与整理收件箱',
        notes: const Value('勾选完成后会自动生成明天的重复待办。'),
        scheduleType: const Value(ScheduleType.scheduled),
        startDate: Value(today),
        recurrenceRuleJson: Value(dailyRule.toJsonString()),
        sortOrder: const Value(2048),
        createdAt: now,
        updatedAt: now,
      ));
      await db.setTodoTags(todayRepeatId, [tagQuickId]);

      // This Evening task
      final eveningTodoId = _uuid.v4();
      await db.upsertTodo(TodosCompanion.insert(
        id: eveningTodoId,
        areaId: Value(areaPersonalId),
        title: '睡前阅读 30 分钟',
        notes: const Value('今晚的轻松任务会单独显示在「今天」下方的「今晚」分区。'),
        scheduleType: const Value(ScheduleType.scheduled),
        startDate: Value(today),
        isEvening: const Value(true),
        sortOrder: const Value(3072),
        createdAt: now,
        updatedAt: now,
      ));
      await db.setTodoTags(eveningTodoId, [tagHomeId]);

      // Upcoming tasks
      await db.upsertTodo(TodosCompanion.insert(
        id: _uuid.v4(),
        projectId: Value(projectQ1Id),
        title: '确认下周迭代需求清单',
        scheduleType: const Value(ScheduleType.scheduled),
        startDate: Value(today.add(const Duration(days: 1))),
        deadline: Value(today.add(const Duration(days: 3))),
        sortOrder: const Value(1024),
        createdAt: now,
        updatedAt: now,
      ));
      await db.upsertTodo(TodosCompanion.insert(
        id: _uuid.v4(),
        projectId: Value(projectTripId),
        title: '预订车票与酒店',
        scheduleType: const Value(ScheduleType.scheduled),
        startDate: Value(today.add(const Duration(days: 3))),
        sortOrder: const Value(2048),
        createdAt: now,
        updatedAt: now,
      ));

      // Project progress items (1 completed, 1 active in Welcome project)
      await db.upsertTodo(TodosCompanion.insert(
        id: _uuid.v4(),
        projectId: Value(projectWelcomeId),
        headingId: Value(headingBasicsId),
        title: '已完成的示例待办（让项目圆环显示进度）',
        scheduleType: const Value(ScheduleType.anytime),
        status: const Value(ItemStatus.completed),
        completedAt: Value(now.subtract(const Duration(hours: 2))),
        sortOrder: const Value(512),
        createdAt: now.subtract(const Duration(hours: 3)),
        updatedAt: now.subtract(const Duration(hours: 2)),
      ));
      await db.upsertTodo(TodosCompanion.insert(
        id: _uuid.v4(),
        projectId: Value(projectWelcomeId),
        headingId: Value(headingProId),
        title: '在设置里尝试导出本地 JSON 备份',
        notes: const Value('所有数据完全保存在本地 SQLite，随时可导出恢复。'),
        scheduleType: const Value(ScheduleType.anytime),
        sortOrder: const Value(3072),
        createdAt: now,
        updatedAt: now,
      ));

      // Someday task
      await db.upsertTodo(TodosCompanion.insert(
        id: _uuid.v4(),
        areaId: Value(areaPersonalId),
        title: '学习一门新乐器',
        notes: const Value('不着急做的事情放进「某天」，复选框会以虚线显示。'),
        scheduleType: const Value(ScheduleType.someday),
        sortOrder: const Value(1024),
        createdAt: now,
        updatedAt: now,
      ));
    });
  }
}
