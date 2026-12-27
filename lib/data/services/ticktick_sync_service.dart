import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/core/utils/sort_order.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/ticktick_models.dart';
import 'package:things_clone/data/services/ticktick_api_client.dart';
import 'package:uuid/uuid.dart';

class TickTickSyncReport {
  final int projectsSynced;
  final int tasksSynced;
  final int completedLocally;
  final int pushedLocalTasks;
  final String? discoveredInboxId;

  const TickTickSyncReport({
    required this.projectsSynced,
    required this.tasksSynced,
    required this.completedLocally,
    required this.pushedLocalTasks,
    this.discoveredInboxId,
  });
}

/// Two-way synchronization engine between local Things Drift SQLite and TickTick Global Open API v1.
/// Keeps local SQLite instant & offline-capable while syncing seamlessly with TickTick across devices.
class TickTickSyncService {
  static const String _tagEvening = 'evening';
  static const String _tagEveningZh = '今晚';
  static const String _tagSomeday = 'someday';
  static const String _tagSomedayZh = '某天';
  static const _uuid = Uuid();

  final AppDatabase db;
  final TickTickApiClient api;

  TickTickSyncService({
    required this.db,
    required this.api,
  });

  /// Full two-way sync:
  /// 1. Pulls Projects, Columns (-> Headings), and active Tasks (including Inbox) from TickTick.
  /// 2. Reconciles tasks completed/removed on other TickTick clients.
  /// 3. Pushes any local offline-created tasks (remoteId == null) up to TickTick.
  Future<TickTickSyncReport> syncAll(TickTickConfig config) async {
    if (!config.isConnected) {
      throw const TickTickApiException(401, '尚未登录授权 TickTick');
    }
    final token = config.accessToken;
    final now = DateTime.now();

    // 1. Fetch all TickTick projects
    final remoteProjects = await api.getProjects(token);
    final activeRemoteProjects = remoteProjects
        .where((p) => !p.closed && (p.kind == null || p.kind == 'TASK'))
        .toList();

    final projectLocalIdByRemoteId = <String, String>{};
    final headingLocalIdByRemoteId = <String, String>{};
    final seenRemoteTaskIds = <String>{};
    String? discoveredInboxId = config.inboxProjectId;
    int tasksSynced = 0;

    // 2. Upsert Projects + fetch each project's columns & tasks
    for (int pIdx = 0; pIdx < activeRemoteProjects.length; pIdx++) {
      final rp = activeRemoteProjects[pIdx];
      final localProjectId = await _upsertLocalProject(
        rp,
        fallbackOrder: (pIdx + 1) * SortOrderUtils.step,
        now: now,
      );
      projectLocalIdByRemoteId[rp.id] = localProjectId;

      final pData = await api.getProjectData(token, rp.id);
      for (int cIdx = 0; cIdx < pData.columns.length; cIdx++) {
        final col = pData.columns[cIdx];
        final localHeadingId = await _upsertLocalHeading(
          col,
          localProjectId: localProjectId,
          fallbackOrder: (cIdx + 1) * SortOrderUtils.step,
          now: now,
        );
        headingLocalIdByRemoteId[col.id] = localHeadingId;
      }

      for (int tIdx = 0; tIdx < pData.tasks.length; tIdx++) {
        final task = pData.tasks[tIdx];
        if (task.id.isEmpty || task.isCompleted) continue;
        seenRemoteTaskIds.add(task.id);
        await _upsertLocalTask(
          task,
          localProjectId: localProjectId,
          localHeadingId: task.columnId != null
              ? headingLocalIdByRemoteId[task.columnId]
              : null,
          isInbox: false,
          fallbackOrder: (tIdx + 1) * SortOrderUtils.step,
          now: now,
        );
        tasksSynced++;
      }
    }

    // 3. Fetch Inbox tasks
    final inboxData = await api.getInboxData(
      token,
      knownInboxId: config.inboxProjectId,
    );
    if (inboxData != null) {
      if (inboxData.project != null && inboxData.project!.id.isNotEmpty) {
        discoveredInboxId = inboxData.project!.id;
      }
      for (int tIdx = 0; tIdx < inboxData.tasks.length; tIdx++) {
        final task = inboxData.tasks[tIdx];
        if (task.id.isEmpty || task.isCompleted) continue;
        if (discoveredInboxId == null && task.projectId.startsWith('inbox')) {
          discoveredInboxId = task.projectId;
        }
        seenRemoteTaskIds.add(task.id);
        await _upsertLocalTask(
          task,
          localProjectId: null,
          localHeadingId: null,
          isInbox: true,
          fallbackOrder: (tIdx + 1) * SortOrderUtils.step,
          now: now,
        );
        tasksSynced++;
      }
    }

    // 4. Reconcile synced tasks that are no longer active on TickTick -> mark completed
    int completedLocally = 0;
    final previouslySynced = await db.getAllSyncedActiveTodos();
    for (final localTodo in previouslySynced) {
      final rid = localTodo.remoteId;
      if (rid != null && !seenRemoteTaskIds.contains(rid)) {
        await db.updateTodoFields(
          localTodo.id,
          TodosCompanion(
            status: const Value(ItemStatus.completed),
            completedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        completedLocally++;
      }
    }

    // 5. Push unsynced local active todos (created offline) to TickTick
    int pushedLocal = 0;
    final allLocalTodos = await (db.select(db.todos)
          ..where((t) =>
              t.remoteId.isNull() &
              t.deletedAt.isNull() &
              t.status.equalsValue(ItemStatus.active)))
        .get();
    for (final localTodo in allLocalTodos) {
      if (localTodo.title.trim().isEmpty) continue;
      final ok = await pushTodoUpsert(
        config.copyWith(inboxProjectId: discoveredInboxId),
        localTodo.id,
      );
      if (ok) pushedLocal++;
    }

    return TickTickSyncReport(
      projectsSynced: activeRemoteProjects.length,
      tasksSynced: tasksSynced,
      completedLocally: completedLocally,
      pushedLocalTasks: pushedLocal,
      discoveredInboxId: discoveredInboxId,
    );
  }

  // -------------------- Local Upsert Helpers --------------------

  Future<String> _upsertLocalProject(
    TickTickProject rp, {
    required double fallbackOrder,
    required DateTime now,
  }) async {
    final existing = await db.getProjectByRemoteId(rp.id);
    if (existing != null) {
      await db.updateProjectFields(
        existing.id,
        ProjectsCompanion(
          title: Value(rp.name),
          status: const Value(ItemStatus.active),
          deletedAt: const Value(null),
          updatedAt: Value(now),
        ),
      );
      return existing.id;
    }

    final id = _uuid.v4();
    await db.upsertProject(ProjectsCompanion.insert(
      id: id,
      title: rp.name,
      scheduleType: const Value(ScheduleType.anytime),
      sortOrder: Value(rp.sortOrder != 0 ? rp.sortOrder.toDouble() : fallbackOrder),
      remoteId: Value(rp.id),
      createdAt: now,
      updatedAt: now,
    ));
    return id;
  }

  Future<String> _upsertLocalHeading(
    TickTickColumn col, {
    required String localProjectId,
    required double fallbackOrder,
    required DateTime now,
  }) async {
    final existing = await db.getHeadingByRemoteId(col.id);
    if (existing != null) {
      await db.updateHeadingFields(
        existing.id,
        HeadingsCompanion(
          projectId: Value(localProjectId),
          title: Value(col.name),
          deletedAt: const Value(null),
          updatedAt: Value(now),
        ),
      );
      return existing.id;
    }

    final id = _uuid.v4();
    await db.upsertHeading(HeadingsCompanion.insert(
      id: id,
      projectId: localProjectId,
      title: col.name,
      sortOrder: Value(col.sortOrder != 0 ? col.sortOrder.toDouble() : fallbackOrder),
      remoteId: Value(col.id),
      createdAt: now,
      updatedAt: now,
    ));
    return id;
  }

  Future<void> _upsertLocalTask(
    TickTickTask task, {
    required String? localProjectId,
    required String? localHeadingId,
    required bool isInbox,
    required double fallbackOrder,
    required DateTime now,
  }) async {
    final existing = await db.getTodoByRemoteId(task.id);

    // Extract special Things tags (evening / someday) vs regular tags
    bool isEvening = false;
    bool isSomeday = false;
    final regularTagNames = <String>[];
    for (final t in task.tags) {
      final low = t.trim().toLowerCase();
      if (low == _tagEvening || low == _tagEveningZh) {
        isEvening = true;
      } else if (low == _tagSomeday || low == _tagSomedayZh) {
        isSomeday = true;
      } else if (t.trim().isNotEmpty) {
        regularTagNames.add(t.trim());
      }
    }

    // Map TickTick dates -> Things When (startDate / reminderTime) + Deadline
    ScheduleType scheduleType;
    DateTime? startDate;
    DateTime? deadline;
    DateTime? reminderTime;

    if (isSomeday) {
      scheduleType = ScheduleType.someday;
    } else if (task.startDate != null) {
      scheduleType = ScheduleType.scheduled;
      startDate = ThingsDateUtils.dateOnly(task.startDate!);
      if (!task.isAllDay) {
        reminderTime = task.startDate;
      }
      if (task.dueDate != null) {
        final dueDay = ThingsDateUtils.dateOnly(task.dueDate!);
        if (dueDay.isAfter(startDate)) {
          deadline = dueDay;
        }
      }
    } else if (task.dueDate != null) {
      scheduleType = ScheduleType.scheduled;
      startDate = ThingsDateUtils.dateOnly(task.dueDate!);
      if (!task.isAllDay) {
        reminderTime = task.dueDate;
      }
    } else {
      scheduleType = isInbox ? ScheduleType.inbox : ScheduleType.anytime;
    }

    final parsedRule = TickTickRruleCodec.fromRepeatFlag(task.repeatFlag);
    final localTodoId = existing?.id ?? _uuid.v4();

    if (existing != null) {
      await db.updateTodoFields(
        existing.id,
        TodosCompanion(
          projectId: Value(localProjectId),
          headingId: Value(localHeadingId),
          title: Value(task.title),
          notes: Value(task.effectiveNotes),
          scheduleType: Value(scheduleType),
          startDate: Value(startDate),
          isEvening: Value(isEvening),
          reminderTime: Value(reminderTime),
          deadline: Value(deadline),
          status: Value(task.isCompleted ? ItemStatus.completed : ItemStatus.active),
          recurrenceRuleJson: Value(parsedRule?.toJsonString()),
          remoteProjectId: Value(task.projectId),
          remoteEtag: Value(task.etag),
          deletedAt: const Value(null),
          updatedAt: Value(now),
        ),
      );
    } else {
      await db.upsertTodo(TodosCompanion.insert(
        id: localTodoId,
        projectId: Value(localProjectId),
        headingId: Value(localHeadingId),
        title: task.title,
        notes: Value(task.effectiveNotes),
        scheduleType: Value(scheduleType),
        startDate: Value(startDate),
        isEvening: Value(isEvening),
        reminderTime: Value(reminderTime),
        deadline: Value(deadline),
        status: Value(task.isCompleted ? ItemStatus.completed : ItemStatus.active),
        sortOrder: Value(task.sortOrder != 0 ? task.sortOrder.toDouble() : fallbackOrder),
        recurrenceRuleJson: Value(parsedRule?.toJsonString()),
        remoteId: Value(task.id),
        remoteProjectId: Value(task.projectId),
        remoteEtag: Value(task.etag),
        createdAt: now,
        updatedAt: now,
      ));
    }

    // Sync Checklist items
    await db.deleteChecklistsForTodo(localTodoId);
    for (int i = 0; i < task.items.length; i++) {
      final item = task.items[i];
      await db.upsertChecklistItem(ChecklistItemsCompanion.insert(
        id: _uuid.v4(),
        todoId: localTodoId,
        title: item.title,
        isCompleted: Value(item.isCompleted),
        sortOrder: Value(item.sortOrder != 0
            ? item.sortOrder.toDouble()
            : (i + 1) * SortOrderUtils.step),
        remoteId: Value(item.id.isNotEmpty ? item.id : null),
        createdAt: now,
        updatedAt: now,
      ));
    }

    // Sync Tags
    if (regularTagNames.isNotEmpty || existing != null) {
      final existingTags = await db.getAllActiveTags();
      final tagByName = {for (final t in existingTags) t.name.toLowerCase(): t};
      final tagIds = <String>[];
      for (final name in regularTagNames) {
        final hit = tagByName[name.toLowerCase()];
        if (hit != null) {
          tagIds.add(hit.id);
        } else {
          final newTagId = _uuid.v4();
          await db.upsertTag(TagsCompanion.insert(
            id: newTagId,
            name: name,
            sortOrder: Value(SortOrderUtils.nextOrder(
              existingTags.map((e) => e.sortOrder),
            )),
            createdAt: now,
            updatedAt: now,
          ));
          tagIds.add(newTagId);
        }
      }
      await db.setTodoTags(localTodoId, tagIds);
    }
  }

  // -------------------- Live Push Methods --------------------

  Future<bool> pushTodoUpsert(TickTickConfig config, String todoId) async {
    if (!config.isConnected) return false;
    try {
      final todo = await db.getTodoById(todoId);
      if (todo == null || todo.deletedAt != null) return false;
      if (todo.title.trim().isEmpty) return false;

      // Resolve remote project ID (if todo belongs to a local project, ensure that project is pushed first)
      String? remoteProjectId = todo.remoteProjectId;
      if (todo.projectId != null) {
        var proj = await db.getProjectById(todo.projectId!);
        if (proj != null && proj.remoteId == null) {
          await pushProjectUpsert(config, proj.id);
          proj = await db.getProjectById(proj.id);
        }
        remoteProjectId = proj?.remoteId;
      } else {
        remoteProjectId = config.inboxProjectId;
      }

      // Resolve remote columnId if todo belongs to a Heading
      String? remoteColumnId;
      if (todo.headingId != null) {
        final heading = await db.getHeadingById(todo.headingId!);
        remoteColumnId = heading?.remoteId;
      }

      final checklist = await db.getChecklistForTodo(todo.id);
      final tagIds = await db.getTagIdsForTodo(todo.id);
      final allTags = await db.getAllActiveTags();
      final tagNameById = {for (final t in allTags) t.id: t.name};

      final tags = <String>[
        for (final tid in tagIds)
          if (tagNameById[tid] != null) tagNameById[tid]!,
        if (todo.isEvening) _tagEvening,
        if (todo.scheduleType == ScheduleType.someday) _tagSomeday,
      ];

      final isAllDay = todo.reminderTime == null;
      DateTime? startDt;
      DateTime? dueDt;
      if (todo.scheduleType == ScheduleType.scheduled &&
          todo.startDate != null) {
        startDt = todo.reminderTime ?? todo.startDate;
        dueDt = todo.deadline ?? startDt;
      } else if (todo.deadline != null) {
        dueDt = todo.deadline;
      }

      final rule = RecurrenceRule.fromJsonString(todo.recurrenceRuleJson);
      final repeatFlag = TickTickRruleCodec.toRepeatFlag(rule);

      final body = <String, dynamic>{
        'title': todo.title,
        'content': todo.notes,
        if (remoteProjectId != null && remoteProjectId.isNotEmpty)
          'projectId': remoteProjectId,
        if (remoteColumnId != null && remoteColumnId.isNotEmpty)
          'columnId': remoteColumnId,
        'isAllDay': isAllDay,
        if (startDt != null) 'startDate': TickTickDateCodec.formatUtc(startDt),
        if (dueDt != null) 'dueDate': TickTickDateCodec.formatUtc(dueDt),
        if (todo.reminderTime != null) 'reminders': ['TRIGGER:PT0S'],
        'repeatFlag': ?repeatFlag,
        'tags': tags,
        'items': [
          for (int i = 0; i < checklist.length; i++)
            {
              if (checklist[i].remoteId != null) 'id': checklist[i].remoteId,
              'title': checklist[i].title,
              'status': checklist[i].isCompleted ? 1 : 0,
              'sortOrder': i,
            },
        ],
      };

      final TickTickTask result;
      if (todo.remoteId == null) {
        result = await api.createTask(config.accessToken, body);
      } else {
        result = await api.updateTask(config.accessToken, todo.remoteId!, body);
      }

      await db.updateTodoFields(
        todo.id,
        TodosCompanion(
          remoteId: Value(result.id),
          remoteProjectId: Value(result.projectId),
          remoteEtag: Value(result.etag),
        ),
      );
      return true;
    } catch (e) {
      debugPrint('TickTick pushTodoUpsert skipped: $e');
      return false;
    }
  }

  Future<void> pushTodoComplete(TickTickConfig config, Todo todo) async {
    if (!config.isConnected || todo.remoteId == null) return;
    try {
      final projectId = todo.remoteProjectId ?? config.inboxProjectId ?? 'inbox';
      await api.completeTask(
        config.accessToken,
        projectId: projectId,
        taskId: todo.remoteId!,
      );
    } catch (e) {
      debugPrint('TickTick pushTodoComplete skipped: $e');
    }
  }

  Future<void> pushTodoDelete(TickTickConfig config, Todo todo) async {
    if (!config.isConnected || todo.remoteId == null) return;
    try {
      final projectId = todo.remoteProjectId ?? config.inboxProjectId ?? 'inbox';
      await api.deleteTask(
        config.accessToken,
        projectId: projectId,
        taskId: todo.remoteId!,
      );
    } catch (e) {
      debugPrint('TickTick pushTodoDelete skipped: $e');
    }
  }

  Future<void> pushProjectUpsert(
    TickTickConfig config,
    String projectId,
  ) async {
    if (!config.isConnected) return;
    try {
      final proj = await db.getProjectById(projectId);
      if (proj == null || proj.deletedAt != null) return;
      if (proj.remoteId == null) {
        final created = await api.createProject(
          config.accessToken,
          name: proj.title,
        );
        await db.updateProjectFields(
          proj.id,
          ProjectsCompanion(remoteId: Value(created.id)),
        );
      } else {
        await api.updateProject(
          config.accessToken,
          proj.remoteId!,
          name: proj.title,
        );
      }
    } catch (e) {
      debugPrint('TickTick pushProjectUpsert skipped: $e');
    }
  }

  Future<void> pushProjectDelete(TickTickConfig config, Project proj) async {
    if (!config.isConnected || proj.remoteId == null) return;
    try {
      await api.deleteProject(config.accessToken, proj.remoteId!);
    } catch (e) {
      debugPrint('TickTick pushProjectDelete skipped: $e');
    }
  }
}
