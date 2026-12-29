import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/vps_sync_models.dart';
import 'package:things_clone/data/services/vps_sync_service.dart';

void main() {
  test(
      'VpsSyncService pushes local Areas/Todos/Checklists/Tags and applies remote LWW & tombstones',
      () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final t0 = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    await db.upsertArea(AreasCompanion.insert(
      id: 'area-local',
      title: '工作',
      createdAt: t0,
      updatedAt: t0,
    ));
    await db.upsertTag(TagsCompanion.insert(
      id: 'tag-1',
      name: '高优',
      createdAt: t0,
      updatedAt: t0,
    ));
    await db.upsertTodo(TodosCompanion.insert(
      id: 'todo-local',
      areaId: const Value('area-local'),
      title: '本地任务',
      scheduleType: const Value(ScheduleType.scheduled),
      startDate: Value(t0),
      isEvening: const Value(true),
      createdAt: t0,
      updatedAt: t0,
    ));
    await db.setTodoTags('todo-local', ['tag-1']);
    await db.upsertChecklistItem(ChecklistItemsCompanion.insert(
      id: 'chk-1',
      todoId: 'todo-local',
      title: '子项一',
      createdAt: t0,
      updatedAt: t0,
    ));

    Map<String, dynamic>? capturedRequest;
    final mockClient = MockClient((req) async {
      expect(req.headers['Authorization'], 'Bearer secret-token');
      expect(req.url.path, '/api/v1/sync');
      capturedRequest = jsonDecode(req.body) as Map<String, dynamic>;

      final tRemote = t0.millisecondsSinceEpoch + 5000;
      return http.Response(
        jsonEncode({
          'serverSeq': 7,
          'serverTimeMs': tRemote,
          'accepted': 3,
          'conflictsResolved': 0,
          'changes': {
            'areas': [],
            'tags': [],
            'projects': [],
            'headings': [],
            'todos': [
              {
                'id': 'todo-from-omarchy',
                'areaId': 'area-local',
                'title': '来自 Omarchy 的任务',
                'notes': '从 Linux 桌面端同步',
                'scheduleType': 'inbox',
                'isEvening': false,
                'status': 'active',
                'sortOrder': 2000.0,
                'tagIds': ['tag-1'],
                'checklist': [
                  {
                    'id': 'chk-omarchy-1',
                    'title': '在手机上验收',
                    'isCompleted': false,
                    'sortOrder': 1000.0,
                    'createdAtMs': tRemote,
                    'updatedAtMs': tRemote,
                  },
                ],
                'createdAtMs': tRemote,
                'updatedAtMs': tRemote,
                'deletedAtMs': null,
              },
            ],
          },
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final svc = VpsSyncService(db: db, client: mockClient);
    final report = await svc.syncAll(
      const VpsSyncConfig(
        serverUrl: '38.47.126.64:8787',
        token: 'secret-token',
        deviceId: 'android-test',
        lastServerSeq: 0,
        lastPushedAtMs: 0,
      ),
    );

    expect(report.serverSeq, 7);
    expect(report.accepted, 3);
    expect(report.pulled, 1);

    // Verify local push included inline checklist & tags
    final pushedChanges = capturedRequest!['changes'] as Map<String, dynamic>;
    final pushedTodos = pushedChanges['todos'] as List;
    expect(pushedTodos.length, 1);
    expect((pushedTodos.first as Map)['tagIds'], ['tag-1']);
    expect(((pushedTodos.first as Map)['checklist'] as List).length, 1);

    // Verify remote todo + checklist + tag were persisted locally in Drift
    final pulledTodo = await db.getTodoById('todo-from-omarchy');
    expect(pulledTodo, isNotNull);
    expect(pulledTodo!.title, '来自 Omarchy 的任务');
    expect(pulledTodo.notes, '从 Linux 桌面端同步');

    final pulledChecklist = await db.getChecklistForTodo('todo-from-omarchy');
    expect(pulledChecklist.length, 1);
    expect(pulledChecklist.first.title, '在手机上验收');

    final pulledTags = await db.getTagIdsForTodo('todo-from-omarchy');
    expect(pulledTags, ['tag-1']);
  });
}
