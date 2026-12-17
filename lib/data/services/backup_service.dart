import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:things_clone/data/database/app_database.dart';

/// Exports and restores the entire SQLite database as portable JSON.
/// Uses UUIDs and timestamps so it also serves as a clean base for future sync.
class BackupService {
  final AppDatabase db;

  BackupService(this.db);

  static const int currentFormatVersion = 1;

  Future<String> exportToJsonString() async {
    final areasList = await db.select(db.areas).get();
    final projectsList = await db.select(db.projects).get();
    final headingsList = await db.select(db.headings).get();
    final todosList = await db.select(db.todos).get();
    final checklistList = await db.select(db.checklistItems).get();
    final tagsList = await db.select(db.tags).get();
    final todoTagsList = await db.select(db.todoTags).get();
    final projectTagsList = await db.select(db.projectTags).get();

    final payload = {
      'formatVersion': currentFormatVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'areas': areasList
          .map((a) => {
                'id': a.id,
                'title': a.title,
                'sortOrder': a.sortOrder,
                'isCollapsed': a.isCollapsed,
                'createdAt': a.createdAt.toIso8601String(),
                'updatedAt': a.updatedAt.toIso8601String(),
                'deletedAt': a.deletedAt?.toIso8601String(),
              })
          .toList(),
      'projects': projectsList
          .map((p) => {
                'id': p.id,
                'areaId': p.areaId,
                'title': p.title,
                'notes': p.notes,
                'scheduleType': p.scheduleType.name,
                'startDate': p.startDate?.toIso8601String(),
                'deadline': p.deadline?.toIso8601String(),
                'status': p.status.name,
                'completedAt': p.completedAt?.toIso8601String(),
                'sortOrder': p.sortOrder,
                'createdAt': p.createdAt.toIso8601String(),
                'updatedAt': p.updatedAt.toIso8601String(),
                'deletedAt': p.deletedAt?.toIso8601String(),
              })
          .toList(),
      'headings': headingsList
          .map((h) => {
                'id': h.id,
                'projectId': h.projectId,
                'title': h.title,
                'sortOrder': h.sortOrder,
                'createdAt': h.createdAt.toIso8601String(),
                'updatedAt': h.updatedAt.toIso8601String(),
                'deletedAt': h.deletedAt?.toIso8601String(),
              })
          .toList(),
      'todos': todosList
          .map((t) => {
                'id': t.id,
                'projectId': t.projectId,
                'areaId': t.areaId,
                'headingId': t.headingId,
                'title': t.title,
                'notes': t.notes,
                'scheduleType': t.scheduleType.name,
                'startDate': t.startDate?.toIso8601String(),
                'isEvening': t.isEvening,
                'reminderTime': t.reminderTime?.toIso8601String(),
                'deadline': t.deadline?.toIso8601String(),
                'status': t.status.name,
                'completedAt': t.completedAt?.toIso8601String(),
                'sortOrder': t.sortOrder,
                'recurrenceRuleJson': t.recurrenceRuleJson,
                'createdAt': t.createdAt.toIso8601String(),
                'updatedAt': t.updatedAt.toIso8601String(),
                'deletedAt': t.deletedAt?.toIso8601String(),
              })
          .toList(),
      'checklistItems': checklistList
          .map((c) => {
                'id': c.id,
                'todoId': c.todoId,
                'title': c.title,
                'isCompleted': c.isCompleted,
                'sortOrder': c.sortOrder,
                'createdAt': c.createdAt.toIso8601String(),
                'updatedAt': c.updatedAt.toIso8601String(),
              })
          .toList(),
      'tags': tagsList
          .map((t) => {
                'id': t.id,
                'name': t.name,
                'sortOrder': t.sortOrder,
                'createdAt': t.createdAt.toIso8601String(),
                'updatedAt': t.updatedAt.toIso8601String(),
                'deletedAt': t.deletedAt?.toIso8601String(),
              })
          .toList(),
      'todoTags': todoTagsList
          .map((tt) => {'todoId': tt.todoId, 'tagId': tt.tagId})
          .toList(),
      'projectTags': projectTagsList
          .map((pt) => {'projectId': pt.projectId, 'tagId': pt.tagId})
          .toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Imports a JSON backup string. If [replaceExisting] is true, clears current data first.
  Future<({int todos, int projects, int areas})> importFromJsonString(
    String rawJson, {
    bool replaceExisting = true,
  }) async {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final areasRaw = (decoded['areas'] as List<dynamic>? ?? []);
    final projectsRaw = (decoded['projects'] as List<dynamic>? ?? []);
    final headingsRaw = (decoded['headings'] as List<dynamic>? ?? []);
    final todosRaw = (decoded['todos'] as List<dynamic>? ?? []);
    final checklistsRaw = (decoded['checklistItems'] as List<dynamic>? ?? []);
    final tagsRaw = (decoded['tags'] as List<dynamic>? ?? []);
    final todoTagsRaw = (decoded['todoTags'] as List<dynamic>? ?? []);
    final projectTagsRaw = (decoded['projectTags'] as List<dynamic>? ?? []);

    DateTime? parseOptDate(dynamic v) =>
        v is String ? DateTime.tryParse(v) : null;
    DateTime parseDate(dynamic v) => parseOptDate(v) ?? DateTime.now();

    await db.transaction(() async {
      if (replaceExisting) {
        await db.clearAllData();
      }

      for (final m in areasRaw.cast<Map<String, dynamic>>()) {
        await db.upsertArea(AreasCompanion.insert(
          id: m['id'] as String,
          title: m['title'] as String,
          sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
          isCollapsed: Value(m['isCollapsed'] as bool? ?? false),
          createdAt: parseDate(m['createdAt']),
          updatedAt: parseDate(m['updatedAt']),
          deletedAt: Value(parseOptDate(m['deletedAt'])),
        ));
      }

      for (final m in projectsRaw.cast<Map<String, dynamic>>()) {
        await db.upsertProject(ProjectsCompanion.insert(
          id: m['id'] as String,
          areaId: Value(m['areaId'] as String?),
          title: m['title'] as String,
          notes: Value(m['notes'] as String? ?? ''),
          scheduleType: Value(ScheduleType.values.firstWhere(
            (e) => e.name == m['scheduleType'],
            orElse: () => ScheduleType.anytime,
          )),
          startDate: Value(parseOptDate(m['startDate'])),
          deadline: Value(parseOptDate(m['deadline'])),
          status: Value(ItemStatus.values.firstWhere(
            (e) => e.name == m['status'],
            orElse: () => ItemStatus.active,
          )),
          completedAt: Value(parseOptDate(m['completedAt'])),
          sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
          createdAt: parseDate(m['createdAt']),
          updatedAt: parseDate(m['updatedAt']),
          deletedAt: Value(parseOptDate(m['deletedAt'])),
        ));
      }

      for (final m in headingsRaw.cast<Map<String, dynamic>>()) {
        await db.upsertHeading(HeadingsCompanion.insert(
          id: m['id'] as String,
          projectId: m['projectId'] as String,
          title: m['title'] as String,
          sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
          createdAt: parseDate(m['createdAt']),
          updatedAt: parseDate(m['updatedAt']),
          deletedAt: Value(parseOptDate(m['deletedAt'])),
        ));
      }

      for (final m in todosRaw.cast<Map<String, dynamic>>()) {
        await db.upsertTodo(TodosCompanion.insert(
          id: m['id'] as String,
          projectId: Value(m['projectId'] as String?),
          areaId: Value(m['areaId'] as String?),
          headingId: Value(m['headingId'] as String?),
          title: m['title'] as String,
          notes: Value(m['notes'] as String? ?? ''),
          scheduleType: Value(ScheduleType.values.firstWhere(
            (e) => e.name == m['scheduleType'],
            orElse: () => ScheduleType.inbox,
          )),
          startDate: Value(parseOptDate(m['startDate'])),
          isEvening: Value(m['isEvening'] as bool? ?? false),
          reminderTime: Value(parseOptDate(m['reminderTime'])),
          deadline: Value(parseOptDate(m['deadline'])),
          status: Value(ItemStatus.values.firstWhere(
            (e) => e.name == m['status'],
            orElse: () => ItemStatus.active,
          )),
          completedAt: Value(parseOptDate(m['completedAt'])),
          sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
          recurrenceRuleJson: Value(m['recurrenceRuleJson'] as String?),
          createdAt: parseDate(m['createdAt']),
          updatedAt: parseDate(m['updatedAt']),
          deletedAt: Value(parseOptDate(m['deletedAt'])),
        ));
      }

      for (final m in checklistsRaw.cast<Map<String, dynamic>>()) {
        await db.upsertChecklistItem(ChecklistItemsCompanion.insert(
          id: m['id'] as String,
          todoId: m['todoId'] as String,
          title: m['title'] as String,
          isCompleted: Value(m['isCompleted'] as bool? ?? false),
          sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
          createdAt: parseDate(m['createdAt']),
          updatedAt: parseDate(m['updatedAt']),
        ));
      }

      for (final m in tagsRaw.cast<Map<String, dynamic>>()) {
        await db.upsertTag(TagsCompanion.insert(
          id: m['id'] as String,
          name: m['name'] as String,
          sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
          createdAt: parseDate(m['createdAt']),
          updatedAt: parseDate(m['updatedAt']),
          deletedAt: Value(parseOptDate(m['deletedAt'])),
        ));
      }

      for (final m in todoTagsRaw.cast<Map<String, dynamic>>()) {
        await db.into(db.todoTags).insertOnConflictUpdate(
              TodoTagsCompanion.insert(
                todoId: m['todoId'] as String,
                tagId: m['tagId'] as String,
              ),
            );
      }

      for (final m in projectTagsRaw.cast<Map<String, dynamic>>()) {
        await db.into(db.projectTags).insertOnConflictUpdate(
              ProjectTagsCompanion.insert(
                projectId: m['projectId'] as String,
                tagId: m['tagId'] as String,
              ),
            );
      }
    });

    return (
      todos: todosRaw.length,
      projects: projectsRaw.length,
      areas: areasRaw.length,
    );
  }
}
