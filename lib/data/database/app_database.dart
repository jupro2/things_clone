import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Schedule buckets matching Things 3's GTD model.
enum ScheduleType {
  inbox,
  anytime,
  someday,
  scheduled,
}

/// Lifecycle status of a To-Do or Project.
enum ItemStatus {
  active,
  completed,
  canceled,
}

class Areas extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  RealColumn get sortOrder => real().withDefault(const Constant(0.0))();
  BoolColumn get isCollapsed => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get areaId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get scheduleType =>
      textEnum<ScheduleType>().withDefault(const Constant('anytime'))();
  DateTimeColumn get startDate => dateTime().nullable()();
  DateTimeColumn get deadline => dateTime().nullable()();
  TextColumn get status =>
      textEnum<ItemStatus>().withDefault(const Constant('active'))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  RealColumn get sortOrder => real().withDefault(const Constant(0.0))();
  TextColumn get remoteId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Headings extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text()();
  TextColumn get title => text()();
  RealColumn get sortOrder => real().withDefault(const Constant(0.0))();
  TextColumn get remoteId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Todos extends Table {
  TextColumn get id => text()();
  TextColumn get projectId => text().nullable()();
  TextColumn get areaId => text().nullable()();
  TextColumn get headingId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get scheduleType =>
      textEnum<ScheduleType>().withDefault(const Constant('inbox'))();
  DateTimeColumn get startDate => dateTime().nullable()();
  BoolColumn get isEvening => boolean().withDefault(const Constant(false))();
  DateTimeColumn get reminderTime => dateTime().nullable()();
  DateTimeColumn get deadline => dateTime().nullable()();
  TextColumn get status =>
      textEnum<ItemStatus>().withDefault(const Constant('active'))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  RealColumn get sortOrder => real().withDefault(const Constant(0.0))();
  TextColumn get recurrenceRuleJson => text().nullable()();
  TextColumn get remoteId => text().nullable()();
  TextColumn get remoteProjectId => text().nullable()();
  TextColumn get remoteEtag => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ChecklistItems extends Table {
  TextColumn get id => text()();
  TextColumn get todoId => text()();
  TextColumn get title => text()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  RealColumn get sortOrder => real().withDefault(const Constant(0.0))();
  TextColumn get remoteId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  RealColumn get sortOrder => real().withDefault(const Constant(0.0))();
  TextColumn get remoteId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class TodoTags extends Table {
  TextColumn get todoId => text()();
  TextColumn get tagId => text()();

  @override
  Set<Column> get primaryKey => {todoId, tagId};
}

class ProjectTags extends Table {
  TextColumn get projectId => text()();
  TextColumn get tagId => text()();

  @override
  Set<Column> get primaryKey => {projectId, tagId};
}

@DriftDatabase(
  tables: [
    Areas,
    Projects,
    Headings,
    Todos,
    ChecklistItems,
    Tags,
    TodoTags,
    ProjectTags,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(projects, projects.remoteId);
            await m.addColumn(headings, headings.remoteId);
            await m.addColumn(todos, todos.remoteId);
            await m.addColumn(todos, todos.remoteProjectId);
            await m.addColumn(todos, todos.remoteEtag);
            await m.addColumn(checklistItems, checklistItems.remoteId);
            await m.addColumn(tags, tags.remoteId);
          }
        },
      );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'things_local_db');
  }

  // -------------------- Streams --------------------

  Stream<List<Area>> watchAllAreas() {
    return (select(areas)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Stream<List<Project>> watchAllProjects() {
    return (select(projects)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Stream<List<Project>> watchTrashedProjects() {
    return (select(projects)
          ..where((t) => t.deletedAt.isNotNull())
          ..orderBy([(t) => OrderingTerm.desc(t.deletedAt)]))
        .watch();
  }

  Stream<List<Heading>> watchAllHeadings() {
    return (select(headings)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Stream<List<Todo>> watchAllNonDeletedTodos() {
    return (select(todos)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.desc(t.createdAt),
          ]))
        .watch();
  }

  Stream<List<Todo>> watchTrashedTodos() {
    return (select(todos)
          ..where((t) => t.deletedAt.isNotNull())
          ..orderBy([(t) => OrderingTerm.desc(t.deletedAt)]))
        .watch();
  }

  Stream<List<ChecklistItem>> watchAllChecklistItems() {
    return (select(checklistItems)
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Stream<List<Tag>> watchAllTags() {
    return (select(tags)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Stream<List<TodoTag>> watchAllTodoTags() {
    return select(todoTags).watch();
  }

  Stream<List<ProjectTag>> watchAllProjectTags() {
    return select(projectTags).watch();
  }

  // -------------------- One-shot Queries --------------------

  Future<bool> hasAnyData() async {
    final todoCount = await select(todos).get();
    final projectCount = await select(projects).get();
    final areaCount = await select(areas).get();
    return todoCount.isNotEmpty ||
        projectCount.isNotEmpty ||
        areaCount.isNotEmpty;
  }

  Future<Todo?> getTodoById(String id) {
    return (select(todos)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Todo?> getTodoByRemoteId(String remoteId) {
    return (select(todos)..where((t) => t.remoteId.equals(remoteId)))
        .getSingleOrNull();
  }

  Future<Project?> getProjectById(String id) {
    return (select(projects)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Project?> getProjectByRemoteId(String remoteId) {
    return (select(projects)..where((t) => t.remoteId.equals(remoteId)))
        .getSingleOrNull();
  }

  Future<Heading?> getHeadingByRemoteId(String remoteId) {
    return (select(headings)..where((t) => t.remoteId.equals(remoteId)))
        .getSingleOrNull();
  }

  Future<Heading?> getHeadingById(String id) {
    return (select(headings)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<Todo>> getAllSyncedActiveTodos() {
    return (select(todos)
          ..where((t) =>
              t.remoteId.isNotNull() &
              t.deletedAt.isNull() &
              t.status.equalsValue(ItemStatus.active)))
        .get();
  }

  Future<List<Tag>> getAllActiveTags() {
    return (select(tags)..where((t) => t.deletedAt.isNull())).get();
  }

  Future<void> deleteChecklistsForTodo(String todoId) {
    return (delete(checklistItems)..where((t) => t.todoId.equals(todoId))).go();
  }

  Future<List<ChecklistItem>> getChecklistForTodo(String todoId) {
    return (select(checklistItems)
          ..where((t) => t.todoId.equals(todoId))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
  }

  Future<List<String>> getTagIdsForTodo(String todoId) async {
    final rows =
        await (select(todoTags)..where((t) => t.todoId.equals(todoId))).get();
    return rows.map((e) => e.tagId).toList();
  }

  // -------------------- Mutations --------------------

  Future<void> upsertArea(AreasCompanion entry) =>
      into(areas).insertOnConflictUpdate(entry);

  Future<void> updateAreaFields(String id, AreasCompanion entry) =>
      (update(areas)..where((t) => t.id.equals(id))).write(entry);

  Future<void> upsertProject(ProjectsCompanion entry) =>
      into(projects).insertOnConflictUpdate(entry);

  Future<void> updateProjectFields(String id, ProjectsCompanion entry) =>
      (update(projects)..where((t) => t.id.equals(id))).write(entry);

  Future<void> upsertHeading(HeadingsCompanion entry) =>
      into(headings).insertOnConflictUpdate(entry);

  Future<void> updateHeadingFields(String id, HeadingsCompanion entry) =>
      (update(headings)..where((t) => t.id.equals(id))).write(entry);

  Future<void> upsertTodo(TodosCompanion entry) =>
      into(todos).insertOnConflictUpdate(entry);

  Future<void> updateTodoFields(String id, TodosCompanion entry) =>
      (update(todos)..where((t) => t.id.equals(id))).write(entry);

  Future<void> upsertChecklistItem(ChecklistItemsCompanion entry) =>
      into(checklistItems).insertOnConflictUpdate(entry);

  Future<void> updateChecklistItemFields(
          String id, ChecklistItemsCompanion entry) =>
      (update(checklistItems)..where((t) => t.id.equals(id))).write(entry);

  Future<void> deleteChecklistItem(String id) =>
      (delete(checklistItems)..where((t) => t.id.equals(id))).go();

  Future<void> upsertTag(TagsCompanion entry) =>
      into(tags).insertOnConflictUpdate(entry);

  Future<void> updateTagFields(String id, TagsCompanion entry) =>
      (update(tags)..where((t) => t.id.equals(id))).write(entry);

  Future<void> setTodoTags(String todoId, List<String> tagIds) async {
    await transaction(() async {
      await (delete(todoTags)..where((t) => t.todoId.equals(todoId))).go();
      for (final tagId in tagIds) {
        await into(todoTags).insertOnConflictUpdate(
          TodoTagsCompanion.insert(todoId: todoId, tagId: tagId),
        );
      }
    });
  }

  Future<void> setProjectTags(String projectId, List<String> tagIds) async {
    await transaction(() async {
      await (delete(projectTags)..where((t) => t.projectId.equals(projectId)))
          .go();
      for (final tagId in tagIds) {
        await into(projectTags).insertOnConflictUpdate(
          ProjectTagsCompanion.insert(projectId: projectId, tagId: tagId),
        );
      }
    });
  }

  Future<void> permanentlyDeleteTodo(String id) async {
    await transaction(() async {
      await (delete(checklistItems)..where((t) => t.todoId.equals(id))).go();
      await (delete(todoTags)..where((t) => t.todoId.equals(id))).go();
      await (delete(todos)..where((t) => t.id.equals(id))).go();
    });
  }

  Future<void> emptyTrash() async {
    await transaction(() async {
      final trashedTodos =
          await (select(todos)..where((t) => t.deletedAt.isNotNull())).get();
      for (final todo in trashedTodos) {
        await (delete(checklistItems)..where((t) => t.todoId.equals(todo.id)))
            .go();
        await (delete(todoTags)..where((t) => t.todoId.equals(todo.id))).go();
      }
      await (delete(todos)..where((t) => t.deletedAt.isNotNull())).go();

      final trashedProjects =
          await (select(projects)..where((t) => t.deletedAt.isNotNull())).get();
      for (final proj in trashedProjects) {
        await (delete(headings)..where((t) => t.projectId.equals(proj.id)))
            .go();
        await (delete(projectTags)..where((t) => t.projectId.equals(proj.id)))
            .go();
      }
      await (delete(projects)..where((t) => t.deletedAt.isNotNull())).go();
    });
  }

  Future<void> clearAllData() async {
    await transaction(() async {
      await delete(todoTags).go();
      await delete(projectTags).go();
      await delete(checklistItems).go();
      await delete(todos).go();
      await delete(headings).go();
      await delete(projects).go();
      await delete(areas).go();
      await delete(tags).go();
    });
  }
}
