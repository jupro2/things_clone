import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/database/app_database.dart';

class TodoWithDetails {
  final Todo todo;
  final List<ChecklistItem> checklist;
  final List<Tag> tags;
  final Project? project;
  final Area? area;
  final Heading? heading;

  const TodoWithDetails({
    required this.todo,
    required this.checklist,
    required this.tags,
    this.project,
    this.area,
    this.heading,
  });

  RecurrenceRule? get recurrenceRule =>
      RecurrenceRule.fromJsonString(todo.recurrenceRuleJson);

  bool get isCompleted => todo.status == ItemStatus.completed;
  bool get isCanceled => todo.status == ItemStatus.canceled;
  bool get isActive => todo.status == ItemStatus.active;
  bool get isSomeday => todo.scheduleType == ScheduleType.someday;

  bool get isScheduledForTodayOrPast =>
      todo.scheduleType == ScheduleType.scheduled &&
      ThingsDateUtils.isTodayOrPast(todo.startDate);

  bool get isScheduledForFuture =>
      todo.scheduleType == ScheduleType.scheduled &&
      todo.startDate != null &&
      ThingsDateUtils.dateOnly(todo.startDate!).isAfter(ThingsDateUtils.today());

  int get completedChecklistCount =>
      checklist.where((c) => c.isCompleted).length;

  /// Context label shown below the title in Today/Anytime/Upcoming views.
  String? get contextLabel {
    if (project != null) return project!.title;
    if (area != null) return area!.title;
    return null;
  }
}

class ProjectWithStats {
  final Project project;
  final Area? area;
  final int activeTodoCount;
  final int completedTodoCount;
  final List<Tag> tags;

  const ProjectWithStats({
    required this.project,
    this.area,
    required this.activeTodoCount,
    required this.completedTodoCount,
    required this.tags,
  });

  int get totalTodoCount => activeTodoCount + completedTodoCount;

  double get progress {
    if (project.status == ItemStatus.completed) return 1.0;
    if (totalTodoCount == 0) return 0.0;
    return completedTodoCount / totalTodoCount;
  }
}

class AreaWithProjects {
  final Area area;
  final List<ProjectWithStats> projects;
  final int directActiveTodoCount;

  const AreaWithProjects({
    required this.area,
    required this.projects,
    required this.directActiveTodoCount,
  });

  int get totalActiveCount =>
      directActiveTodoCount +
      projects.fold<int>(0, (sum, p) => sum + p.activeTodoCount);
}

class SmartListCounts {
  final int inbox;
  final int today;
  final int todayOverdueDeadlines;
  final int upcoming;
  final int anytime;
  final int someday;
  final int logbook;
  final int trash;

  const SmartListCounts({
    this.inbox = 0,
    this.today = 0,
    this.todayOverdueDeadlines = 0,
    this.upcoming = 0,
    this.anytime = 0,
    this.someday = 0,
    this.logbook = 0,
    this.trash = 0,
  });
}

enum SmartListType {
  inbox,
  today,
  upcoming,
  anytime,
  someday,
  logbook,
  trash,
}
