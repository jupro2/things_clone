import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/core/utils/sort_order.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/ticktick_models.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/data/services/notification_service.dart';
import 'package:things_clone/data/services/ticktick_sync_service.dart';
import 'package:things_clone/providers/database_provider.dart';
import 'package:things_clone/providers/ticktick_providers.dart';
import 'package:things_clone/providers/vps_sync_providers.dart';
import 'package:uuid/uuid.dart';

final todoActionsProvider = Provider<TodoActionsController>((ref) {
  return TodoActionsController(
    db: ref.watch(appDatabaseProvider),
    notifications: ref.watch(notificationServiceProvider),
    tickTickSync: ref.watch(tickTickSyncServiceProvider),
    readTickTickConfig: () => ref.read(tickTickSyncProvider).config,
    onLocalMutation: () => ref.read(vpsSyncProvider.notifier).scheduleAutoSync(),
  );
});

class TodoActionsController {
  final AppDatabase db;
  final NotificationService notifications;
  final TickTickSyncService? tickTickSync;
  final TickTickConfig Function()? readTickTickConfig;
  final void Function()? onLocalMutation;
  static const _uuid = Uuid();

  TodoActionsController({
    required this.db,
    required this.notifications,
    this.tickTickSync,
    this.readTickTickConfig,
    this.onLocalMutation,
  });

  void _notifyLocalMutation() => onLocalMutation?.call();

  void _syncTodoBackground(String todoId) {
    _notifyLocalMutation();
    final sync = tickTickSync;
    final cfg = readTickTickConfig?.call();
    if (sync != null && cfg != null && cfg.isConnected) {
      unawaited(sync.pushTodoUpsert(cfg, todoId));
    }
  }

  void _syncProjectBackground(String projectId) {
    _notifyLocalMutation();
    final sync = tickTickSync;
    final cfg = readTickTickConfig?.call();
    if (sync != null && cfg != null && cfg.isConnected) {
      unawaited(sync.pushProjectUpsert(cfg, projectId));
    }
  }

  // ==================== To-Do Actions ====================

  Future<String> createTodo({
    String title = '',
    String notes = '',
    ScheduleType scheduleType = ScheduleType.inbox,
    DateTime? startDate,
    bool isEvening = false,
    DateTime? reminderTime,
    DateTime? deadline,
    RecurrenceRule? recurrenceRule,
    String? projectId,
    String? areaId,
    String? headingId,
    List<String> tagIds = const [],
    List<String> checklistTitles = const [],
    bool insertAtTop = false,
    double? customSortOrder,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final double sortOrder;
    if (customSortOrder != null) {
      sortOrder = customSortOrder;
    } else {
      final existing = await db.select(db.todos).get();
      final orders = existing.map((e) => e.sortOrder);
      sortOrder = insertAtTop
          ? SortOrderUtils.firstOrder(orders)
          : SortOrderUtils.nextOrder(orders);
    }

    // If added inside a Project or Area and scheduleType was default inbox, upgrade to anytime
    var effectiveSchedule =
        (scheduleType == ScheduleType.inbox &&
                (projectId != null || areaId != null))
            ? ScheduleType.anytime
            : scheduleType;

    // Repeating tasks in Things 3 need a start date; default to today if unscheduled.
    var effectiveStartDate =
        startDate != null ? ThingsDateUtils.dateOnly(startDate) : null;
    if (recurrenceRule != null &&
        (effectiveSchedule != ScheduleType.scheduled ||
            effectiveStartDate == null)) {
      effectiveSchedule = ScheduleType.scheduled;
      effectiveStartDate = ThingsDateUtils.today();
    }

    final effectiveReminder =
        effectiveSchedule == ScheduleType.scheduled ? reminderTime : null;

    await db.transaction(() async {
      await db.upsertTodo(TodosCompanion.insert(
        id: id,
        title: title,
        notes: Value(notes),
        scheduleType: Value(effectiveSchedule),
        startDate: Value(effectiveStartDate),
        isEvening: Value(
          effectiveSchedule == ScheduleType.scheduled ? isEvening : false,
        ),
        reminderTime: Value(effectiveReminder),
        deadline:
            Value(deadline != null ? ThingsDateUtils.dateOnly(deadline) : null),
        recurrenceRuleJson: Value(recurrenceRule?.toJsonString()),
        projectId: Value(projectId),
        areaId: Value(areaId),
        headingId: Value(headingId),
        sortOrder: Value(sortOrder),
        createdAt: now,
        updatedAt: now,
      ));

      if (tagIds.isNotEmpty) {
        await db.setTodoTags(id, tagIds);
      }

      var checkOrder = SortOrderUtils.step;
      for (final raw in checklistTitles) {
        final trimmed = raw.trim();
        if (trimmed.isEmpty) continue;
        await db.upsertChecklistItem(ChecklistItemsCompanion.insert(
          id: _uuid.v4(),
          todoId: id,
          title: trimmed,
          sortOrder: Value(checkOrder),
          createdAt: now,
          updatedAt: now,
        ));
        checkOrder += SortOrderUtils.step;
      }
    });

    if (effectiveReminder != null) {
      await notifications.scheduleTodoReminder(
        todoId: id,
        title: title.trim().isNotEmpty ? title.trim() : '待办提醒',
        body: notes,
        reminderTime: effectiveReminder,
      );
    }

    if (title.trim().isNotEmpty) {
      _syncTodoBackground(id);
    }
    return id;
  }

  Future<void> _refreshScheduledReminderIfAny(String todoId) async {
    final todo = await db.getTodoById(todoId);
    if (todo == null ||
        todo.deletedAt != null ||
        todo.status != ItemStatus.active ||
        todo.scheduleType != ScheduleType.scheduled ||
        todo.reminderTime == null) {
      await notifications.cancelTodoReminder(todoId);
      return;
    }
    if (todo.reminderTime!.isAfter(DateTime.now())) {
      final checklist = await db.getChecklistForTodo(todoId);
      await notifications.scheduleTodoReminder(
        todoId: todoId,
        title: todo.title,
        body: todo.notes,
        reminderTime: todo.reminderTime!,
        checklist: checklist,
        deadline: todo.deadline,
      );
    }
  }

  Future<void> updateTodoText(
    String todoId, {
    String? title,
    String? notes,
  }) async {
    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        title: title != null ? Value(title) : const Value.absent(),
        notes: notes != null ? Value(notes) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await _refreshScheduledReminderIfAny(todoId);
    _syncTodoBackground(todoId);
  }

  Future<void> setTodoSchedule(
    String todoId, {
    required ScheduleType scheduleType,
    DateTime? startDate,
    bool isEvening = false,
    DateTime? reminderTime,
    bool clearReminder = false,
  }) async {
    final existing = await db.getTodoById(todoId);
    final effectiveReminder =
        clearReminder ? null : (reminderTime ?? existing?.reminderTime);

    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        scheduleType: Value(scheduleType),
        startDate: Value(
          scheduleType == ScheduleType.scheduled && startDate != null
              ? ThingsDateUtils.dateOnly(startDate)
              : null,
        ),
        isEvening: Value(
          scheduleType == ScheduleType.scheduled ? isEvening : false,
        ),
        reminderTime: Value(
          scheduleType == ScheduleType.scheduled ? effectiveReminder : null,
        ),
        updatedAt: Value(DateTime.now()),
      ),
    );

    if (scheduleType == ScheduleType.scheduled && effectiveReminder != null) {
      final checklist = await db.getChecklistForTodo(todoId);
      await notifications.scheduleTodoReminder(
        todoId: todoId,
        title: existing?.title.isNotEmpty == true ? existing!.title : '待办提醒',
        body: existing?.notes,
        reminderTime: effectiveReminder,
        checklist: checklist,
        deadline: existing?.deadline,
      );
    } else {
      await notifications.cancelTodoReminder(todoId);
    }
    _syncTodoBackground(todoId);
  }

  Future<void> snoozeTodoMinutes(String todoId, int minutes) async {
    final existing = await db.getTodoById(todoId);
    if (existing == null) return;
    final nextReminder = DateTime.now().add(Duration(minutes: minutes));
    await setTodoSchedule(
      todoId,
      scheduleType: ScheduleType.scheduled,
      startDate: ThingsDateUtils.dateOnly(nextReminder),
      isEvening: existing.isEvening,
      reminderTime: nextReminder,
    );
  }

  Future<void> snoozeTodoToTomorrow(String todoId) async {
    final existing = await db.getTodoById(todoId);
    if (existing == null) return;
    final tmr = ThingsDateUtils.tomorrow();
    final hour = existing.reminderTime?.hour ?? 9;
    final minute = existing.reminderTime?.minute ?? 0;
    final nextReminder = DateTime(tmr.year, tmr.month, tmr.day, hour, minute);
    await setTodoSchedule(
      todoId,
      scheduleType: ScheduleType.scheduled,
      startDate: tmr,
      isEvening: false,
      reminderTime: nextReminder,
    );
  }

  Future<void> setTodoDeadline(String todoId, DateTime? deadline) async {
    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        deadline: Value(
          deadline != null ? ThingsDateUtils.dateOnly(deadline) : null,
        ),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _syncTodoBackground(todoId);
  }

  Future<void> setTodoRecurrence(String todoId, RecurrenceRule? rule) async {
    final existing = await db.getTodoById(todoId);
    final now = DateTime.now();

    // Repeating tasks in Things 3 need a start date; default to today if unscheduled.
    final needsStartDate = rule != null &&
        (existing == null ||
            existing.scheduleType != ScheduleType.scheduled ||
            existing.startDate == null);

    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        recurrenceRuleJson: Value(rule?.toJsonString()),
        scheduleType: needsStartDate
            ? const Value(ScheduleType.scheduled)
            : const Value.absent(),
        startDate: needsStartDate
            ? Value(ThingsDateUtils.today())
            : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
    _syncTodoBackground(todoId);
  }

  Future<void> moveTodo(
    String todoId, {
    String? projectId,
    String? areaId,
    String? headingId,
    bool moveToInbox = false,
  }) async {
    final existing = await db.getTodoById(todoId);
    ScheduleType? nextSchedule;
    if (moveToInbox) {
      nextSchedule = ScheduleType.inbox;
    } else if (existing?.scheduleType == ScheduleType.inbox &&
        (projectId != null || areaId != null)) {
      nextSchedule = ScheduleType.anytime;
    }

    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        projectId: Value(moveToInbox ? null : projectId),
        areaId: Value(moveToInbox ? null : areaId),
        headingId: Value(moveToInbox ? null : headingId),
        scheduleType:
            nextSchedule != null ? Value(nextSchedule) : const Value.absent(),
        startDate: moveToInbox ? const Value(null) : const Value.absent(),
        isEvening: moveToInbox ? const Value(false) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _syncTodoBackground(todoId);
  }

  /// Toggles completion status. If a repeating task is completed, automatically spawns
  /// the next occurrence (preserving checklist items, tags, project/area/heading, and reminder time-of-day).
  Future<void> toggleTodoComplete(Todo todo) async {
    final now = DateTime.now();
    if (todo.status == ItemStatus.active) {
      await db.updateTodoFields(
        todo.id,
        TodosCompanion(
          status: const Value(ItemStatus.completed),
          completedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
      await notifications.cancelTodoReminder(todo.id);
      _notifyLocalMutation();
      final sync = tickTickSync;
      final cfg = readTickTickConfig?.call();
      if (sync != null && cfg != null && cfg.isConnected) {
        unawaited(sync.pushTodoComplete(cfg, todo));
      }

      // Handle repeating task spawning
      final rule = RecurrenceRule.fromJsonString(todo.recurrenceRuleJson);
      if (rule != null) {
        final nextDate = rule.nextOccurrence(
          currentStartDate: todo.startDate,
          completedAt: now,
        );
        if (nextDate != null) {
          await _spawnNextRecurrence(todo, nextDate, now);
        }
      }
    } else {
      // Restore from completed/canceled back to active
      await db.updateTodoFields(
        todo.id,
        TodosCompanion(
          status: const Value(ItemStatus.active),
          completedAt: const Value(null),
          updatedAt: Value(now),
        ),
      );
      _notifyLocalMutation();
    }
  }

  Future<void> cancelTodo(String todoId) async {
    final now = DateTime.now();
    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        status: const Value(ItemStatus.canceled),
        completedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await notifications.cancelTodoReminder(todoId);
    _notifyLocalMutation();
  }

  Future<void> _spawnNextRecurrence(
    Todo source,
    DateTime nextStartDate,
    DateTime now,
  ) async {
    final newId = _uuid.v4();
    DateTime? nextDeadline;
    if (source.deadline != null && source.startDate != null) {
      final offset = ThingsDateUtils.dateOnly(source.deadline!)
          .difference(ThingsDateUtils.dateOnly(source.startDate!));
      nextDeadline = nextStartDate.add(offset);
    }
    DateTime? nextReminder;
    if (source.reminderTime != null) {
      nextReminder = DateTime(
        nextStartDate.year,
        nextStartDate.month,
        nextStartDate.day,
        source.reminderTime!.hour,
        source.reminderTime!.minute,
      );
    }

    await db.transaction(() async {
      await db.upsertTodo(TodosCompanion.insert(
        id: newId,
        projectId: Value(source.projectId),
        areaId: Value(source.areaId),
        headingId: Value(source.headingId),
        title: source.title,
        notes: Value(source.notes),
        scheduleType: const Value(ScheduleType.scheduled),
        startDate: Value(nextStartDate),
        isEvening: Value(source.isEvening),
        reminderTime: Value(nextReminder),
        deadline: Value(nextDeadline),
        status: const Value(ItemStatus.active),
        sortOrder: Value(source.sortOrder + 0.5),
        recurrenceRuleJson: Value(source.recurrenceRuleJson),
        createdAt: now,
        updatedAt: now,
      ));

      // Copy checklist items (reset to unchecked)
      final items = await db.getChecklistForTodo(source.id);
      for (final c in items) {
        await db.upsertChecklistItem(ChecklistItemsCompanion.insert(
          id: _uuid.v4(),
          todoId: newId,
          title: c.title,
          isCompleted: const Value(false),
          sortOrder: Value(c.sortOrder),
          createdAt: now,
          updatedAt: now,
        ));
      }

      // Copy tags
      final tagIds = await db.getTagIdsForTodo(source.id);
      if (tagIds.isNotEmpty) {
        await db.setTodoTags(newId, tagIds);
      }
    });

    if (nextReminder != null) {
      await notifications.scheduleTodoReminder(
        todoId: newId,
        title: source.title,
        body: source.notes,
        reminderTime: nextReminder,
      );
    }
  }

  Future<void> softDeleteTodo(String todoId) async {
    final existing = await db.getTodoById(todoId);
    final now = DateTime.now();
    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    await notifications.cancelTodoReminder(todoId);
    _notifyLocalMutation();
    final sync = tickTickSync;
    final cfg = readTickTickConfig?.call();
    if (existing != null && sync != null && cfg != null && cfg.isConnected) {
      unawaited(sync.pushTodoDelete(cfg, existing));
    }
  }

  Future<void> restoreTodo(String todoId) async {
    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await _refreshScheduledReminderIfAny(todoId);
    _notifyLocalMutation();
  }

  Future<void> permanentlyDeleteTodo(String todoId) =>
      db.permanentlyDeleteTodo(todoId);

  Future<void> emptyTrash() => db.emptyTrash();

  Future<void> reorderTodos(
    List<TodoWithDetails> currentList,
    int oldIndex,
    int newIndex,
  ) async {
    if (oldIndex < 0 || oldIndex >= currentList.length) return;
    if (oldIndex == newIndex) return;

    final moved = currentList[oldIndex];
    final remaining = [...currentList]..removeAt(oldIndex);
    final clampedIndex = newIndex.clamp(0, remaining.length);
    final before =
        clampedIndex > 0 ? remaining[clampedIndex - 1].todo.sortOrder : null;
    final after = clampedIndex < remaining.length
        ? remaining[clampedIndex].todo.sortOrder
        : null;
    final newOrder = SortOrderUtils.between(before, after);

    await db.updateTodoFields(
      moved.todo.id,
      TodosCompanion(
        sortOrder: Value(newOrder),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalMutation();
  }

  Future<void> moveTodoWithinToday(
    String todoId, {
    required bool isEvening,
    required double newSortOrder,
  }) async {
    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        isEvening: Value(isEvening),
        sortOrder: Value(newSortOrder),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _syncTodoBackground(todoId);
  }

  Future<void> moveTodoWithinProject(
    String todoId, {
    required String? headingId,
    required double newSortOrder,
  }) async {
    await db.updateTodoFields(
      todoId,
      TodosCompanion(
        headingId: Value(headingId),
        sortOrder: Value(newSortOrder),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _syncTodoBackground(todoId);
  }

  // ==================== Checklist Actions ====================

  Future<void> _touchTodoUpdatedAt(String todoId) async {
    await db.updateTodoFields(
      todoId,
      TodosCompanion(updatedAt: Value(DateTime.now())),
    );
  }

  Future<String> addChecklistItem(String todoId, String title) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final existing = await db.getChecklistForTodo(todoId);
    final order = SortOrderUtils.nextOrder(existing.map((e) => e.sortOrder));
    await db.upsertChecklistItem(ChecklistItemsCompanion.insert(
      id: id,
      todoId: todoId,
      title: title,
      sortOrder: Value(order),
      createdAt: now,
      updatedAt: now,
    ));
    await _touchTodoUpdatedAt(todoId);
    await _refreshScheduledReminderIfAny(todoId);
    _syncTodoBackground(todoId);
    return id;
  }

  Future<void> toggleChecklistItem(ChecklistItem item) async {
    await db.updateChecklistItemFields(
      item.id,
      ChecklistItemsCompanion(
        isCompleted: Value(!item.isCompleted),
        updatedAt: Value(DateTime.now()),
      ),
    );
    await _touchTodoUpdatedAt(item.todoId);
    await _refreshScheduledReminderIfAny(item.todoId);
    _syncTodoBackground(item.todoId);
  }

  Future<void> updateChecklistItemTitle(
    String id,
    String title, {
    String? todoId,
  }) async {
    await db.updateChecklistItemFields(
      id,
      ChecklistItemsCompanion(
        title: Value(title),
        updatedAt: Value(DateTime.now()),
      ),
    );
    if (todoId != null) {
      await _touchTodoUpdatedAt(todoId);
      await _refreshScheduledReminderIfAny(todoId);
      _syncTodoBackground(todoId);
    }
  }

  Future<void> deleteChecklistItem(String id, {String? todoId}) async {
    await db.deleteChecklistItem(id);
    if (todoId != null) {
      await _touchTodoUpdatedAt(todoId);
      await _refreshScheduledReminderIfAny(todoId);
      _syncTodoBackground(todoId);
    }
  }

  // ==================== Tag Actions ====================

  Future<String> createTag(String name) async {
    final trimmed = name.trim();
    final now = DateTime.now();
    final id = _uuid.v4();
    final existing = await db.select(db.tags).get();
    final order = SortOrderUtils.nextOrder(existing.map((e) => e.sortOrder));
    await db.upsertTag(TagsCompanion.insert(
      id: id,
      name: trimmed,
      sortOrder: Value(order),
      createdAt: now,
      updatedAt: now,
    ));
    _notifyLocalMutation();
    return id;
  }

  Future<void> deleteTag(String tagId) async {
    final now = DateTime.now();
    await db.updateTagFields(
      tagId,
      TagsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    _notifyLocalMutation();
  }

  Future<void> setTodoTags(String todoId, List<String> tagIds) async {
    await db.setTodoTags(todoId, tagIds);
    await _touchTodoUpdatedAt(todoId);
    _syncTodoBackground(todoId);
  }

  // ==================== Project, Area & Heading Actions ====================

  Future<String> createArea(String title) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final existing = await db.select(db.areas).get();
    final order = SortOrderUtils.nextOrder(existing.map((e) => e.sortOrder));
    await db.upsertArea(AreasCompanion.insert(
      id: id,
      title: title.trim().isEmpty ? '新领域' : title.trim(),
      sortOrder: Value(order),
      createdAt: now,
      updatedAt: now,
    ));
    _notifyLocalMutation();
    return id;
  }

  Future<void> renameArea(String areaId, String title) async {
    await db.updateAreaFields(
      areaId,
      AreasCompanion(
        title: Value(title.trim()),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalMutation();
  }

  Future<void> toggleAreaCollapsed(Area area) async {
    await db.updateAreaFields(
      area.id,
      AreasCompanion(
        isCollapsed: Value(!area.isCollapsed),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalMutation();
  }

  Future<void> deleteArea(String areaId) async {
    final now = DateTime.now();
    await db.updateAreaFields(
      areaId,
      AreasCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    _notifyLocalMutation();
  }

  Future<String> createProject({
    required String title,
    String notes = '',
    String? areaId,
    DateTime? deadline,
    ScheduleType scheduleType = ScheduleType.anytime,
  }) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final existing = await db.select(db.projects).get();
    final order = SortOrderUtils.nextOrder(existing.map((e) => e.sortOrder));
    await db.upsertProject(ProjectsCompanion.insert(
      id: id,
      areaId: Value(areaId),
      title: title.trim().isEmpty ? '新项目' : title.trim(),
      notes: Value(notes),
      scheduleType: Value(scheduleType),
      deadline:
          Value(deadline != null ? ThingsDateUtils.dateOnly(deadline) : null),
      sortOrder: Value(order),
      createdAt: now,
      updatedAt: now,
    ));
    _syncProjectBackground(id);
    return id;
  }

  Future<void> updateProject(
    String projectId, {
    String? title,
    String? notes,
    DateTime? deadline,
    bool clearDeadline = false,
    ScheduleType? scheduleType,
    DateTime? startDate,
    String? areaId,
    bool clearArea = false,
  }) async {
    await db.updateProjectFields(
      projectId,
      ProjectsCompanion(
        title: title != null ? Value(title) : const Value.absent(),
        notes: notes != null ? Value(notes) : const Value.absent(),
        deadline: clearDeadline
            ? const Value(null)
            : (deadline != null
                ? Value(ThingsDateUtils.dateOnly(deadline))
                : const Value.absent()),
        scheduleType:
            scheduleType != null ? Value(scheduleType) : const Value.absent(),
        startDate: startDate != null
            ? Value(ThingsDateUtils.dateOnly(startDate))
            : const Value.absent(),
        areaId: clearArea
            ? const Value(null)
            : (areaId != null ? Value(areaId) : const Value.absent()),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalMutation();
  }

  Future<void> completeProject(String projectId) async {
    final now = DateTime.now();
    await db.updateProjectFields(
      projectId,
      ProjectsCompanion(
        status: const Value(ItemStatus.completed),
        completedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    _notifyLocalMutation();
  }

  Future<void> softDeleteProject(String projectId) async {
    final existing = await db.getProjectById(projectId);
    final now = DateTime.now();
    await db.updateProjectFields(
      projectId,
      ProjectsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    _notifyLocalMutation();
    final sync = tickTickSync;
    final cfg = readTickTickConfig?.call();
    if (existing != null && sync != null && cfg != null && cfg.isConnected) {
      unawaited(sync.pushProjectDelete(cfg, existing));
    }
  }

  Future<void> restoreProject(String projectId) async {
    await db.updateProjectFields(
      projectId,
      ProjectsCompanion(
        deletedAt: const Value(null),
        status: const Value(ItemStatus.active),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalMutation();
  }

  Future<String> createHeading(String projectId, String title) async {
    final now = DateTime.now();
    final id = _uuid.v4();
    final existing = await (db.select(db.headings)
          ..where((t) => t.projectId.equals(projectId)))
        .get();
    final order = SortOrderUtils.nextOrder(existing.map((e) => e.sortOrder));
    await db.upsertHeading(HeadingsCompanion.insert(
      id: id,
      projectId: projectId,
      title: title.trim().isEmpty ? '新标题' : title.trim(),
      sortOrder: Value(order),
      createdAt: now,
      updatedAt: now,
    ));
    _notifyLocalMutation();
    return id;
  }

  Future<void> renameHeading(String headingId, String title) async {
    await db.updateHeadingFields(
      headingId,
      HeadingsCompanion(
        title: Value(title.trim()),
        updatedAt: Value(DateTime.now()),
      ),
    );
    _notifyLocalMutation();
  }

  Future<void> deleteHeading(String headingId) async {
    final now = DateTime.now();
    await db.transaction(() async {
      // Detach todos from deleted heading so they remain visible in the project
      await (db.update(db.todos)..where((t) => t.headingId.equals(headingId)))
          .write(TodosCompanion(
        headingId: const Value(null),
        updatedAt: Value(now),
      ));
      await db.updateHeadingFields(
        headingId,
        HeadingsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
    });
    _notifyLocalMutation();
  }
}
