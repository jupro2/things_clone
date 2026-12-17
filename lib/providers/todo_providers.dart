import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/database_provider.dart';
import 'package:things_clone/providers/ui_state_providers.dart';

// -------------------- Raw Reactive Streams --------------------

final areasStreamProvider = StreamProvider<List<Area>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllAreas();
});

final projectsStreamProvider = StreamProvider<List<Project>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllProjects();
});

final trashedProjectsStreamProvider = StreamProvider<List<Project>>((ref) {
  return ref.watch(appDatabaseProvider).watchTrashedProjects();
});

final headingsStreamProvider = StreamProvider<List<Heading>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllHeadings();
});

final todosStreamProvider = StreamProvider<List<Todo>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllNonDeletedTodos();
});

final trashedTodosStreamProvider = StreamProvider<List<Todo>>((ref) {
  return ref.watch(appDatabaseProvider).watchTrashedTodos();
});

final checklistItemsStreamProvider = StreamProvider<List<ChecklistItem>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllChecklistItems();
});

final tagsStreamProvider = StreamProvider<List<Tag>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllTags();
});

final todoTagsStreamProvider = StreamProvider<List<TodoTag>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllTodoTags();
});

final projectTagsStreamProvider = StreamProvider<List<ProjectTag>>((ref) {
  return ref.watch(appDatabaseProvider).watchAllProjectTags();
});

// -------------------- Enriched Hydrated View Models --------------------

final allTodosWithDetailsProvider = Provider<List<TodoWithDetails>>((ref) {
  final todos = ref.watch(todosStreamProvider).value ?? const [];
  final checklists = ref.watch(checklistItemsStreamProvider).value ?? const [];
  final tags = ref.watch(tagsStreamProvider).value ?? const [];
  final todoTags = ref.watch(todoTagsStreamProvider).value ?? const [];
  final projects = ref.watch(projectsStreamProvider).value ?? const [];
  final areas = ref.watch(areasStreamProvider).value ?? const [];
  final headings = ref.watch(headingsStreamProvider).value ?? const [];

  final tagById = {for (final t in tags) t.id: t};
  final projectById = {for (final p in projects) p.id: p};
  final areaById = {for (final a in areas) a.id: a};
  final headingById = {for (final h in headings) h.id: h};

  final checklistsByTodo = <String, List<ChecklistItem>>{};
  for (final item in checklists) {
    (checklistsByTodo[item.todoId] ??= []).add(item);
  }

  final tagsByTodo = <String, List<Tag>>{};
  for (final tt in todoTags) {
    final tag = tagById[tt.tagId];
    if (tag != null) {
      (tagsByTodo[tt.todoId] ??= []).add(tag);
    }
  }

  return todos.map((todo) {
    final project = todo.projectId != null ? projectById[todo.projectId] : null;
    final effectiveAreaId = todo.areaId ?? project?.areaId;
    final area = effectiveAreaId != null ? areaById[effectiveAreaId] : null;
    final heading = todo.headingId != null ? headingById[todo.headingId] : null;

    return TodoWithDetails(
      todo: todo,
      checklist: checklistsByTodo[todo.id] ?? const [],
      tags: tagsByTodo[todo.id] ?? const [],
      project: project,
      area: area,
      heading: heading,
    );
  }).toList();
});

final projectsWithStatsProvider = Provider<List<ProjectWithStats>>((ref) {
  final projects = ref.watch(projectsStreamProvider).value ?? const [];
  final areas = ref.watch(areasStreamProvider).value ?? const [];
  final todos = ref.watch(todosStreamProvider).value ?? const [];
  final tags = ref.watch(tagsStreamProvider).value ?? const [];
  final projectTags = ref.watch(projectTagsStreamProvider).value ?? const [];

  final areaById = {for (final a in areas) a.id: a};
  final tagById = {for (final t in tags) t.id: t};

  final activeCounts = <String, int>{};
  final completedCounts = <String, int>{};
  for (final todo in todos) {
    final pid = todo.projectId;
    if (pid == null) continue;
    if (todo.status == ItemStatus.active) {
      activeCounts[pid] = (activeCounts[pid] ?? 0) + 1;
    } else if (todo.status == ItemStatus.completed) {
      completedCounts[pid] = (completedCounts[pid] ?? 0) + 1;
    }
  }

  final tagsByProject = <String, List<Tag>>{};
  for (final pt in projectTags) {
    final tag = tagById[pt.tagId];
    if (tag != null) {
      (tagsByProject[pt.projectId] ??= []).add(tag);
    }
  }

  return projects
      .where((p) => p.status == ItemStatus.active)
      .map((p) => ProjectWithStats(
            project: p,
            area: p.areaId != null ? areaById[p.areaId] : null,
            activeTodoCount: activeCounts[p.id] ?? 0,
            completedTodoCount: completedCounts[p.id] ?? 0,
            tags: tagsByProject[p.id] ?? const [],
          ))
      .toList();
});

/// Standalone projects not belonging to any Area (shown directly on Home screen).
final standaloneProjectsProvider = Provider<List<ProjectWithStats>>((ref) {
  return ref
      .watch(projectsWithStatsProvider)
      .where((p) => p.project.areaId == null)
      .toList();
});

final areasWithProjectsProvider = Provider<List<AreaWithProjects>>((ref) {
  final areas = ref.watch(areasStreamProvider).value ?? const [];
  final allProjects = ref.watch(projectsWithStatsProvider);
  final todos = ref.watch(todosStreamProvider).value ?? const [];

  final projectsByArea = <String, List<ProjectWithStats>>{};
  for (final p in allProjects) {
    final aid = p.project.areaId;
    if (aid != null) {
      (projectsByArea[aid] ??= []).add(p);
    }
  }

  final directActiveCounts = <String, int>{};
  for (final t in todos) {
    if (t.status == ItemStatus.active &&
        t.areaId != null &&
        t.projectId == null) {
      directActiveCounts[t.areaId!] = (directActiveCounts[t.areaId!] ?? 0) + 1;
    }
  }

  return areas
      .map((a) => AreaWithProjects(
            area: a,
            projects: projectsByArea[a.id] ?? const [],
            directActiveTodoCount: directActiveCounts[a.id] ?? 0,
          ))
      .toList();
});

// -------------------- Smart Lists (Authentic Things 3 Filtering) --------------------

bool _isParentProjectInactive(TodoWithDetails item) {
  final p = item.project;
  if (p == null) return false;
  return p.status != ItemStatus.active || p.scheduleType == ScheduleType.someday;
}

final inboxTodosProvider = Provider<List<TodoWithDetails>>((ref) {
  return ref
      .watch(allTodosWithDetailsProvider)
      .where((t) =>
          t.isActive &&
          t.todo.scheduleType == ScheduleType.inbox &&
          t.todo.projectId == null &&
          t.todo.areaId == null)
      .toList();
});

final todayTodosProvider = Provider<List<TodoWithDetails>>((ref) {
  ref.watch(currentDayProvider);
  return ref
      .watch(allTodosWithDetailsProvider)
      .where((t) =>
          t.isActive &&
          !_isParentProjectInactive(t) &&
          (t.isScheduledForTodayOrPast ||
              (t.todo.deadline != null &&
                  ThingsDateUtils.isTodayOrPast(t.todo.deadline))))
      .toList();
});

final todayDaytimeTodosProvider = Provider<List<TodoWithDetails>>((ref) {
  return ref
      .watch(todayTodosProvider)
      .where((t) => !t.todo.isEvening)
      .toList();
});

final todayEveningTodosProvider = Provider<List<TodoWithDetails>>((ref) {
  return ref
      .watch(todayTodosProvider)
      .where((t) => t.todo.isEvening)
      .toList();
});

final upcomingTodosProvider = Provider<List<TodoWithDetails>>((ref) {
  ref.watch(currentDayProvider);
  final list = ref
      .watch(allTodosWithDetailsProvider)
      .where((t) =>
          t.isActive &&
          !_isParentProjectInactive(t) &&
          t.isScheduledForFuture)
      .toList();
  list.sort((a, b) {
    final cmp = a.todo.startDate!.compareTo(b.todo.startDate!);
    if (cmp != 0) return cmp;
    return a.todo.sortOrder.compareTo(b.todo.sortOrder);
  });
  return list;
});

final anytimeTodosProvider = Provider<List<TodoWithDetails>>((ref) {
  ref.watch(currentDayProvider);
  return ref
      .watch(allTodosWithDetailsProvider)
      .where((t) =>
          t.isActive &&
          !_isParentProjectInactive(t) &&
          (t.todo.scheduleType == ScheduleType.anytime ||
              t.isScheduledForTodayOrPast))
      .toList();
});

final somedayTodosProvider = Provider<List<TodoWithDetails>>((ref) {
  return ref
      .watch(allTodosWithDetailsProvider)
      .where((t) =>
          t.isActive &&
          (t.todo.scheduleType == ScheduleType.someday ||
              t.project?.scheduleType == ScheduleType.someday))
      .toList();
});

final logbookTodosProvider = Provider<List<TodoWithDetails>>((ref) {
  final list = ref
      .watch(allTodosWithDetailsProvider)
      .where((t) => t.isCompleted || t.isCanceled)
      .toList();
  list.sort((a, b) {
    final aTime = a.todo.completedAt ?? a.todo.updatedAt;
    final bTime = b.todo.completedAt ?? b.todo.updatedAt;
    return bTime.compareTo(aTime);
  });
  return list;
});

final smartListCountsProvider = Provider<SmartListCounts>((ref) {
  final inbox = ref.watch(inboxTodosProvider);
  final today = ref.watch(todayTodosProvider);
  final upcoming = ref.watch(upcomingTodosProvider);
  final anytime = ref.watch(anytimeTodosProvider);
  final someday = ref.watch(somedayTodosProvider);
  final logbook = ref.watch(logbookTodosProvider);
  final trashedTodos = ref.watch(trashedTodosStreamProvider).value ?? const [];
  final trashedProjects =
      ref.watch(trashedProjectsStreamProvider).value ?? const [];

  final overdueDeadlines = today
      .where((t) =>
          t.todo.deadline != null &&
          ThingsDateUtils.isDeadlineUrgent(t.todo.deadline!))
      .length;

  return SmartListCounts(
    inbox: inbox.length,
    today: today.length,
    todayOverdueDeadlines: overdueDeadlines,
    upcoming: upcoming.length,
    anytime: anytime.length,
    someday: someday.length,
    logbook: logbook.length,
    trash: trashedTodos.length + trashedProjects.length,
  );
});

// -------------------- Project & Area Specific Providers --------------------

final projectTodosProvider =
    Provider.family<List<TodoWithDetails>, String>((ref, projectId) {
  return ref
      .watch(allTodosWithDetailsProvider)
      .where((t) => t.isActive && t.todo.projectId == projectId)
      .toList();
});

final projectCompletedTodosProvider =
    Provider.family<List<TodoWithDetails>, String>((ref, projectId) {
  return ref
      .watch(allTodosWithDetailsProvider)
      .where((t) => !t.isActive && t.todo.projectId == projectId)
      .toList();
});

final projectHeadingsProvider =
    Provider.family<List<Heading>, String>((ref, projectId) {
  final all = ref.watch(headingsStreamProvider).value ?? const [];
  return all.where((h) => h.projectId == projectId).toList();
});

final areaDirectTodosProvider =
    Provider.family<List<TodoWithDetails>, String>((ref, areaId) {
  return ref
      .watch(allTodosWithDetailsProvider)
      .where((t) =>
          t.isActive && t.todo.areaId == areaId && t.todo.projectId == null)
      .toList();
});
