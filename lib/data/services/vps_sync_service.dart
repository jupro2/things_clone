import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/vps_sync_models.dart';

/// Lossless bidirectional delta sync engine against the self-hosted Go + SQLite VPS server.
/// Uses server-assigned monotonic `serverSeq` cursors and row-level LWW (`updatedAtMs`)
/// with soft-delete tombstones (`deletedAtMs`).
class VpsSyncService {
  final AppDatabase db;
  final http.Client client;

  VpsSyncService({
    required this.db,
    http.Client? client,
  }) : client = client ?? http.Client();

  void dispose() => client.close();

  Future<VpsHealthInfo> checkHealth(String rawBaseUrl) async {
    final base = VpsSyncConfig(serverUrl: rawBaseUrl).normalizedBaseUrl;
    if (base.isEmpty) {
      throw const VpsSyncException(0, '请先填写 VPS 服务地址');
    }
    try {
      final resp = await client
          .get(Uri.parse('$base/api/v1/health'))
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) {
        throw VpsSyncException(
          resp.statusCode,
          '服务返回异常状态码 (${resp.statusCode})',
        );
      }
      final map = jsonDecode(resp.body) as Map<String, dynamic>;
      return VpsHealthInfo.fromJson(map);
    } on VpsSyncException {
      rethrow;
    } catch (e) {
      throw VpsSyncException(0, '无法连接到 VPS：$e');
    }
  }

  Future<VpsHealthInfo> verifyConnection({
    required String serverUrl,
    required String token,
  }) async {
    final health = await checkHealth(serverUrl);
    final base = VpsSyncConfig(serverUrl: serverUrl).normalizedBaseUrl;
    final resp = await client.get(
      Uri.parse('$base/api/v1/snapshot'),
      headers: {
        'Authorization': 'Bearer ${token.trim()}',
      },
    ).timeout(const Duration(seconds: 10));

    if (resp.statusCode == 401) {
      throw const VpsSyncException(401, 'Token 验证失败，请检查同步密钥是否正确');
    }
    if (resp.statusCode != 200) {
      throw VpsSyncException(
        resp.statusCode,
        '鉴权校验失败 (${resp.statusCode})',
      );
    }
    return health;
  }

  Future<VpsSyncReport> syncAll(VpsSyncConfig config) async {
    final base = config.normalizedBaseUrl;
    if (base.isEmpty || config.token.trim().isEmpty) {
      throw const VpsSyncException(400, '尚未配置 VPS 地址或密钥');
    }

    final syncStartedMs = DateTime.now().millisecondsSinceEpoch;
    final cutoffMs = config.lastPushedAtMs;

    // 1. Collect all local rows (including soft-deleted tombstones) modified since cutoffMs
    final allAreas = await db.select(db.areas).get();
    final allTags = await db.select(db.tags).get();
    final allProjects = await db.select(db.projects).get();
    final allHeadings = await db.select(db.headings).get();
    final allTodos = await db.select(db.todos).get();
    final allChecklists = await db.select(db.checklistItems).get();
    final allTodoTags = await db.select(db.todoTags).get();
    final allProjectTags = await db.select(db.projectTags).get();

    final checklistsByTodo = <String, List<ChecklistItem>>{};
    for (final c in allChecklists) {
      (checklistsByTodo[c.todoId] ??= []).add(c);
    }
    final tagIdsByTodo = <String, List<String>>{};
    for (final tt in allTodoTags) {
      (tagIdsByTodo[tt.todoId] ??= []).add(tt.tagId);
    }
    final tagIdsByProject = <String, List<String>>{};
    for (final pt in allProjectTags) {
      (tagIdsByProject[pt.projectId] ??= []).add(pt.tagId);
    }

    int maxPushedUpdatedAt = cutoffMs;
    bool shouldPush(DateTime updatedAt) {
      final ms = updatedAt.millisecondsSinceEpoch;
      if (ms > cutoffMs) {
        if (ms > maxPushedUpdatedAt) maxPushedUpdatedAt = ms;
        return true;
      }
      return false;
    }

    final pushAreas = [
      for (final a in allAreas)
        if (shouldPush(a.updatedAt)) _encodeArea(a),
    ];
    final pushTags = [
      for (final t in allTags)
        if (shouldPush(t.updatedAt)) _encodeTag(t),
    ];
    final pushProjects = [
      for (final p in allProjects)
        if (shouldPush(p.updatedAt))
          _encodeProject(p, tagIdsByProject[p.id] ?? const []),
    ];
    final pushHeadings = [
      for (final h in allHeadings)
        if (shouldPush(h.updatedAt)) _encodeHeading(h),
    ];
    final pushTodos = [
      for (final t in allTodos)
        if (shouldPush(t.updatedAt))
          _encodeTodo(
            t,
            tagIds: tagIdsByTodo[t.id] ?? const [],
            checklist: checklistsByTodo[t.id] ?? const [],
          ),
    ];

    // 2. Single atomic Push + Pull HTTP request
    final payload = {
      'deviceId': config.deviceId.isEmpty ? 'android-client' : config.deviceId,
      'sinceSeq': config.lastServerSeq,
      'changes': {
        'areas': pushAreas,
        'tags': pushTags,
        'projects': pushProjects,
        'headings': pushHeadings,
        'todos': pushTodos,
      },
    };

    final http.Response resp;
    try {
      resp = await client
          .post(
            Uri.parse('$base/api/v1/sync'),
            headers: {
              'Authorization': 'Bearer ${config.token.trim()}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw VpsSyncException(0, '同步网络请求失败：$e');
    }

    if (resp.statusCode == 401) {
      throw const VpsSyncException(401, '同步密钥无效 (401)');
    }
    if (resp.statusCode != 200) {
      throw VpsSyncException(
        resp.statusCode,
        '同步失败 (${resp.statusCode}): ${resp.body}',
      );
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final serverSeq = (data['serverSeq'] as num?)?.toInt() ?? config.lastServerSeq;
    final accepted = (data['accepted'] as num?)?.toInt() ?? 0;
    final conflictsResolved = (data['conflictsResolved'] as num?)?.toInt() ?? 0;
    final changes = data['changes'] as Map<String, dynamic>? ?? const {};

    // 3. Apply pulled changes transactionally in dependency order
    int pulledCount = 0;
    int maxPulledUpdatedAt = maxPushedUpdatedAt;

    await db.transaction(() async {
      final inAreas = (changes['areas'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      for (final m in inAreas) {
        final appliedMs = await _applyArea(m);
        if (appliedMs != null) {
          pulledCount++;
          maxPulledUpdatedAt = max(maxPulledUpdatedAt, appliedMs);
        }
      }

      final inTags = (changes['tags'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      for (final m in inTags) {
        final appliedMs = await _applyTag(m);
        if (appliedMs != null) {
          pulledCount++;
          maxPulledUpdatedAt = max(maxPulledUpdatedAt, appliedMs);
        }
      }

      final inProjects = (changes['projects'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      for (final m in inProjects) {
        final appliedMs = await _applyProject(m);
        if (appliedMs != null) {
          pulledCount++;
          maxPulledUpdatedAt = max(maxPulledUpdatedAt, appliedMs);
        }
      }

      final inHeadings = (changes['headings'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      for (final m in inHeadings) {
        final appliedMs = await _applyHeading(m);
        if (appliedMs != null) {
          pulledCount++;
          maxPulledUpdatedAt = max(maxPulledUpdatedAt, appliedMs);
        }
      }

      final inTodos = (changes['todos'] as List? ?? const [])
          .cast<Map<String, dynamic>>();
      for (final m in inTodos) {
        final appliedMs = await _applyTodo(m);
        if (appliedMs != null) {
          pulledCount++;
          maxPulledUpdatedAt = max(maxPulledUpdatedAt, appliedMs);
        }
      }
    });

    final nextPushedAtMs = max(max(maxPulledUpdatedAt, syncStartedMs), cutoffMs);
    return VpsSyncReport(
      serverSeq: serverSeq,
      accepted: accepted,
      pulled: pulledCount,
      conflictsResolved: conflictsResolved,
      nextPushedAtMs: nextPushedAtMs,
    );
  }

  // -------------------- Encoders --------------------

  Map<String, dynamic> _encodeArea(Area a) => {
        'id': a.id,
        'title': a.title,
        'sortOrder': a.sortOrder,
        'isCollapsed': a.isCollapsed,
        'createdAtMs': a.createdAt.millisecondsSinceEpoch,
        'updatedAtMs': a.updatedAt.millisecondsSinceEpoch,
        'deletedAtMs': a.deletedAt?.millisecondsSinceEpoch,
      };

  Map<String, dynamic> _encodeTag(Tag t) => {
        'id': t.id,
        'name': t.name,
        'sortOrder': t.sortOrder,
        'createdAtMs': t.createdAt.millisecondsSinceEpoch,
        'updatedAtMs': t.updatedAt.millisecondsSinceEpoch,
        'deletedAtMs': t.deletedAt?.millisecondsSinceEpoch,
      };

  Map<String, dynamic> _encodeProject(Project p, List<String> tagIds) => {
        'id': p.id,
        'areaId': p.areaId,
        'title': p.title,
        'notes': p.notes,
        'scheduleType': p.scheduleType.name,
        'startDateMs': p.startDate?.millisecondsSinceEpoch,
        'deadlineMs': p.deadline?.millisecondsSinceEpoch,
        'status': p.status.name,
        'completedAtMs': p.completedAt?.millisecondsSinceEpoch,
        'sortOrder': p.sortOrder,
        'tagIds': tagIds,
        'createdAtMs': p.createdAt.millisecondsSinceEpoch,
        'updatedAtMs': p.updatedAt.millisecondsSinceEpoch,
        'deletedAtMs': p.deletedAt?.millisecondsSinceEpoch,
      };

  Map<String, dynamic> _encodeHeading(Heading h) => {
        'id': h.id,
        'projectId': h.projectId,
        'title': h.title,
        'sortOrder': h.sortOrder,
        'createdAtMs': h.createdAt.millisecondsSinceEpoch,
        'updatedAtMs': h.updatedAt.millisecondsSinceEpoch,
        'deletedAtMs': h.deletedAt?.millisecondsSinceEpoch,
      };

  Map<String, dynamic> _encodeTodo(
    Todo t, {
    required List<String> tagIds,
    required List<ChecklistItem> checklist,
  }) =>
      {
        'id': t.id,
        'projectId': t.projectId,
        'areaId': t.areaId,
        'headingId': t.headingId,
        'title': t.title,
        'notes': t.notes,
        'scheduleType': t.scheduleType.name,
        'startDateMs': t.startDate?.millisecondsSinceEpoch,
        'isEvening': t.isEvening,
        'reminderTimeMs': t.reminderTime?.millisecondsSinceEpoch,
        'deadlineMs': t.deadline?.millisecondsSinceEpoch,
        'status': t.status.name,
        'completedAtMs': t.completedAt?.millisecondsSinceEpoch,
        'sortOrder': t.sortOrder,
        'recurrenceRuleJson': t.recurrenceRuleJson,
        'tagIds': tagIds,
        'checklist': [
          for (final c in checklist)
            {
              'id': c.id,
              'title': c.title,
              'isCompleted': c.isCompleted,
              'sortOrder': c.sortOrder,
              'createdAtMs': c.createdAt.millisecondsSinceEpoch,
              'updatedAtMs': c.updatedAt.millisecondsSinceEpoch,
            },
        ],
        'createdAtMs': t.createdAt.millisecondsSinceEpoch,
        'updatedAtMs': t.updatedAt.millisecondsSinceEpoch,
        'deletedAtMs': t.deletedAt?.millisecondsSinceEpoch,
      };

  // -------------------- Decoders / LWW Upserts --------------------

  DateTime? _dt(dynamic ms) =>
      ms is num ? DateTime.fromMillisecondsSinceEpoch(ms.toInt()) : null;

  ScheduleType _parseSchedule(String? raw) => ScheduleType.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => ScheduleType.inbox,
      );

  ItemStatus _parseStatus(String? raw) => ItemStatus.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => ItemStatus.active,
      );

  Future<int?> _applyArea(Map<String, dynamic> m) async {
    final id = m['id'] as String?;
    final updatedAtMs = (m['updatedAtMs'] as num?)?.toInt();
    if (id == null || id.isEmpty || updatedAtMs == null) return null;

    final existing = await (db.select(db.areas)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing != null &&
        existing.updatedAt.millisecondsSinceEpoch > updatedAtMs) {
      return null;
    }

    await db.upsertArea(AreasCompanion.insert(
      id: id,
      title: m['title'] as String? ?? '领域',
      sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
      isCollapsed: Value(m['isCollapsed'] as bool? ?? false),
      createdAt:
          _dt(m['createdAtMs']) ?? DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      deletedAt: Value(_dt(m['deletedAtMs'])),
    ));
    return updatedAtMs;
  }

  Future<int?> _applyTag(Map<String, dynamic> m) async {
    final id = m['id'] as String?;
    final updatedAtMs = (m['updatedAtMs'] as num?)?.toInt();
    if (id == null || id.isEmpty || updatedAtMs == null) return null;

    final existing = await (db.select(db.tags)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing != null &&
        existing.updatedAt.millisecondsSinceEpoch > updatedAtMs) {
      return null;
    }

    await db.upsertTag(TagsCompanion.insert(
      id: id,
      name: m['name'] as String? ?? '标签',
      sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
      createdAt:
          _dt(m['createdAtMs']) ?? DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      deletedAt: Value(_dt(m['deletedAtMs'])),
    ));
    return updatedAtMs;
  }

  Future<int?> _applyProject(Map<String, dynamic> m) async {
    final id = m['id'] as String?;
    final updatedAtMs = (m['updatedAtMs'] as num?)?.toInt();
    if (id == null || id.isEmpty || updatedAtMs == null) return null;

    final existing = await (db.select(db.projects)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing != null &&
        existing.updatedAt.millisecondsSinceEpoch > updatedAtMs) {
      return null;
    }

    await db.upsertProject(ProjectsCompanion.insert(
      id: id,
      areaId: Value(m['areaId'] as String?),
      title: m['title'] as String? ?? '项目',
      notes: Value(m['notes'] as String? ?? ''),
      scheduleType: Value(_parseSchedule(m['scheduleType'] as String?)),
      startDate: Value(_dt(m['startDateMs'])),
      deadline: Value(_dt(m['deadlineMs'])),
      status: Value(_parseStatus(m['status'] as String?)),
      completedAt: Value(_dt(m['completedAtMs'])),
      sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
      remoteId: Value(existing?.remoteId),
      createdAt:
          _dt(m['createdAtMs']) ?? DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      deletedAt: Value(_dt(m['deletedAtMs'])),
    ));

    if (m['tagIds'] is List) {
      final tagIds = (m['tagIds'] as List).whereType<String>().toList();
      await (db.delete(db.projectTags)..where((t) => t.projectId.equals(id)))
          .go();
      for (final tid in tagIds) {
        await db.into(db.projectTags).insertOnConflictUpdate(
              ProjectTagsCompanion.insert(projectId: id, tagId: tid),
            );
      }
    }
    return updatedAtMs;
  }

  Future<int?> _applyHeading(Map<String, dynamic> m) async {
    final id = m['id'] as String?;
    final projectId = m['projectId'] as String?;
    final updatedAtMs = (m['updatedAtMs'] as num?)?.toInt();
    if (id == null ||
        id.isEmpty ||
        projectId == null ||
        projectId.isEmpty ||
        updatedAtMs == null) {
      return null;
    }

    final existing = await (db.select(db.headings)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing != null &&
        existing.updatedAt.millisecondsSinceEpoch > updatedAtMs) {
      return null;
    }

    await db.upsertHeading(HeadingsCompanion.insert(
      id: id,
      projectId: projectId,
      title: m['title'] as String? ?? '标题',
      sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
      remoteId: Value(existing?.remoteId),
      createdAt:
          _dt(m['createdAtMs']) ?? DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      deletedAt: Value(_dt(m['deletedAtMs'])),
    ));
    return updatedAtMs;
  }

  Future<int?> _applyTodo(Map<String, dynamic> m) async {
    final id = m['id'] as String?;
    final updatedAtMs = (m['updatedAtMs'] as num?)?.toInt();
    if (id == null || id.isEmpty || updatedAtMs == null) return null;

    final existing = await (db.select(db.todos)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing != null &&
        existing.updatedAt.millisecondsSinceEpoch > updatedAtMs) {
      return null;
    }

    await db.upsertTodo(TodosCompanion.insert(
      id: id,
      projectId: Value(m['projectId'] as String?),
      areaId: Value(m['areaId'] as String?),
      headingId: Value(m['headingId'] as String?),
      title: m['title'] as String? ?? '',
      notes: Value(m['notes'] as String? ?? ''),
      scheduleType: Value(_parseSchedule(m['scheduleType'] as String?)),
      startDate: Value(_dt(m['startDateMs'])),
      isEvening: Value(m['isEvening'] as bool? ?? false),
      reminderTime: Value(_dt(m['reminderTimeMs'])),
      deadline: Value(_dt(m['deadlineMs'])),
      status: Value(_parseStatus(m['status'] as String?)),
      completedAt: Value(_dt(m['completedAtMs'])),
      sortOrder: Value((m['sortOrder'] as num?)?.toDouble() ?? 0.0),
      recurrenceRuleJson: Value(m['recurrenceRuleJson'] as String?),
      remoteId: Value(existing?.remoteId),
      remoteProjectId: Value(existing?.remoteProjectId),
      remoteEtag: Value(existing?.remoteEtag),
      createdAt:
          _dt(m['createdAtMs']) ?? DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      deletedAt: Value(_dt(m['deletedAtMs'])),
    ));

    if (m['tagIds'] is List) {
      final tagIds = (m['tagIds'] as List).whereType<String>().toList();
      await db.setTodoTags(id, tagIds);
    }

    if (m['checklist'] is List) {
      await db.deleteChecklistsForTodo(id);
      final items = (m['checklist'] as List).whereType<Map<String, dynamic>>();
      int idx = 0;
      for (final c in items) {
        final cid = c['id'] as String?;
        if (cid == null || cid.isEmpty) continue;
        final cUpdated = _dt(c['updatedAtMs']) ??
            DateTime.fromMillisecondsSinceEpoch(updatedAtMs);
        await db.upsertChecklistItem(ChecklistItemsCompanion.insert(
          id: cid,
          todoId: id,
          title: c['title'] as String? ?? '',
          isCompleted: Value(c['isCompleted'] as bool? ?? false),
          sortOrder: Value(
            (c['sortOrder'] as num?)?.toDouble() ?? (idx + 1) * 1000.0,
          ),
          createdAt: _dt(c['createdAtMs']) ?? cUpdated,
          updatedAt: cUpdated,
        ));
        idx++;
      }
    }
    return updatedAtMs;
  }
}
