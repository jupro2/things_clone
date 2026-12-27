import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/ticktick_models.dart';
import 'package:things_clone/data/services/notification_service.dart';
import 'package:things_clone/data/services/ticktick_api_client.dart';
import 'package:things_clone/data/services/ticktick_sync_service.dart';
import 'package:things_clone/providers/actions_provider.dart';

void main() {
  group('TickTick Codecs', () {
    test('RRULE bidirectional conversion preserves frequency, interval, weekdays',
        () {
      const rule = RecurrenceRule(
        mode: RecurrenceMode.regularly,
        frequency: RecurrenceFrequency.weekly,
        interval: 2,
        weekdays: [DateTime.monday, DateTime.wednesday, DateTime.friday],
      );
      final flag = TickTickRruleCodec.toRepeatFlag(rule);
      expect(flag, 'RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE,FR');

      final parsed = TickTickRruleCodec.fromRepeatFlag(flag);
      expect(parsed?.frequency, RecurrenceFrequency.weekly);
      expect(parsed?.interval, 2);
      expect(parsed?.weekdays, [1, 3, 5]);
    });

    test('DateCodec parses +0000 and formats back cleanly', () {
      final dt = TickTickDateCodec.parse('2026-12-27T08:30:00.000+0000');
      expect(dt, isNotNull);
      expect(dt!.toUtc().hour, 8);
      expect(dt.toUtc().minute, 30);
      expect(
        TickTickDateCodec.formatUtc(dt),
        '2026-12-27T08:30:00+0000',
      );
    });
  });

  group('TickTickSyncService two-way sync', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('pulls projects, columns, tasks, inbox, and pushes offline local todo',
        () async {
      final createdRemotePayloads = <Map<String, dynamic>>[];

      final mockHttp = MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'GET' && path == '/open/v1/project') {
          return http.Response(
            jsonEncode([
              {'id': 'tt_proj_1', 'name': 'Work Sprint', 'kind': 'TASK'},
            ]),
            200,
          );
        }
        if (request.method == 'GET' &&
            path == '/open/v1/project/tt_proj_1/data') {
          return http.Response(
            jsonEncode({
              'project': {'id': 'tt_proj_1', 'name': 'Work Sprint'},
              'columns': [
                {'id': 'tt_col_1', 'projectId': 'tt_proj_1', 'name': 'In Progress'},
              ],
              'tasks': [
                {
                  'id': 'tt_task_1',
                  'projectId': 'tt_proj_1',
                  'columnId': 'tt_col_1',
                  'title': 'Review PR',
                  'content': 'Check API latency',
                  'isAllDay': false,
                  'startDate': '2026-12-27T09:00:00.000+0000',
                  'repeatFlag': 'RRULE:FREQ=DAILY;INTERVAL=1',
                  'tags': ['backend', 'evening'],
                  'items': [
                    {'id': 'ci_1', 'title': 'Verify unit tests', 'status': 0},
                  ],
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'GET' && path == '/open/v1/project/inbox/data') {
          return http.Response(
            jsonEncode({
              'project': {'id': 'inbox12345', 'name': 'Inbox'},
              'tasks': [
                {
                  'id': 'tt_inbox_1',
                  'projectId': 'inbox12345',
                  'title': 'Buy coffee beans',
                  'tags': ['someday'],
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'POST' && path == '/open/v1/task') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          createdRemotePayloads.add(body);
          return http.Response(
            jsonEncode({
              'id': 'tt_created_99',
              'projectId': body['projectId'] ?? 'inbox12345',
              'title': body['title'],
            }),
            200,
          );
        }
        return http.Response('Not found: $path', 404);
      });

      final api = TickTickApiClient(httpClient: mockHttp);
      final sync = TickTickSyncService(db: db, api: api);
      final actions = TodoActionsController(
        db: db,
        notifications: NotificationService(),
      );

      // Create an offline local task before connecting
      final localId = await actions.createTodo(
        title: 'Offline Idea',
        scheduleType: ScheduleType.inbox,
      );

      const cfg = TickTickConfig(accessToken: 'fake_bearer_token');
      final report = await sync.syncAll(cfg);

      expect(report.projectsSynced, 1);
      expect(report.tasksSynced, 2);
      expect(report.pushedLocalTasks, 1);
      expect(report.discoveredInboxId, 'inbox12345');

      // Verify remote project & column -> heading mapped cleanly
      final localProj = await db.getProjectByRemoteId('tt_proj_1');
      expect(localProj?.title, 'Work Sprint');
      final localHeading = await db.getHeadingByRemoteId('tt_col_1');
      expect(localHeading?.title, 'In Progress');

      // Verify remote task with evening tag, repeat rule, and checklist
      final pulledTask = await db.getTodoByRemoteId('tt_task_1');
      expect(pulledTask, isNotNull);
      expect(pulledTask!.title, 'Review PR');
      expect(pulledTask.headingId, localHeading!.id);
      expect(pulledTask.isEvening, isTrue);
      expect(pulledTask.recurrenceRuleJson, isNotNull);

      final checklist = await db.getChecklistForTodo(pulledTask.id);
      expect(checklist.single.title, 'Verify unit tests');

      // Verify inbox someday tag mapping
      final inboxTask = await db.getTodoByRemoteId('tt_inbox_1');
      expect(inboxTask?.scheduleType, ScheduleType.someday);

      // Verify offline task was pushed and assigned remoteId
      expect(createdRemotePayloads.length, 1);
      expect(createdRemotePayloads.first['title'], 'Offline Idea');
      final syncedLocal = await db.getTodoById(localId);
      expect(syncedLocal?.remoteId, 'tt_created_99');
    });
  });
}
