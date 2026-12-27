import 'package:things_clone/core/models/recurrence_rule.dart';

/// Persisted TickTick Global (ticktick.com) synchronization configuration.
class TickTickConfig {
  final String clientId;
  final String clientSecret;
  final String accessToken;
  final String? inboxProjectId;
  final bool autoSync;
  final DateTime? lastSyncAt;

  const TickTickConfig({
    this.clientId = '',
    this.clientSecret = '',
    this.accessToken = '',
    this.inboxProjectId,
    this.autoSync = true,
    this.lastSyncAt,
  });

  bool get isConnected => accessToken.trim().isNotEmpty;

  TickTickConfig copyWith({
    String? clientId,
    String? clientSecret,
    String? accessToken,
    String? inboxProjectId,
    bool clearInboxId = false,
    bool? autoSync,
    DateTime? lastSyncAt,
    bool clearLastSync = false,
  }) {
    return TickTickConfig(
      clientId: clientId ?? this.clientId,
      clientSecret: clientSecret ?? this.clientSecret,
      accessToken: accessToken ?? this.accessToken,
      inboxProjectId:
          clearInboxId ? null : (inboxProjectId ?? this.inboxProjectId),
      autoSync: autoSync ?? this.autoSync,
      lastSyncAt: clearLastSync ? null : (lastSyncAt ?? this.lastSyncAt),
    );
  }

  Map<String, dynamic> toJson() => {
        'clientId': clientId,
        'clientSecret': clientSecret,
        'accessToken': accessToken,
        'inboxProjectId': inboxProjectId,
        'autoSync': autoSync,
        'lastSyncAt': lastSyncAt?.toIso8601String(),
      };

  static TickTickConfig fromJson(Map<String, dynamic>? map) {
    if (map == null) return const TickTickConfig();
    return TickTickConfig(
      clientId: map['clientId'] as String? ?? '',
      clientSecret: map['clientSecret'] as String? ?? '',
      accessToken: map['accessToken'] as String? ?? '',
      inboxProjectId: map['inboxProjectId'] as String?,
      autoSync: map['autoSync'] as bool? ?? true,
      lastSyncAt: map['lastSyncAt'] is String
          ? DateTime.tryParse(map['lastSyncAt'] as String)
          : null,
    );
  }
}

class TickTickProject {
  final String id;
  final String name;
  final String? color;
  final int sortOrder;
  final bool closed;
  final String? kind;

  const TickTickProject({
    required this.id,
    required this.name,
    this.color,
    this.sortOrder = 0,
    this.closed = false,
    this.kind,
  });

  factory TickTickProject.fromJson(Map<String, dynamic> json) {
    return TickTickProject(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      color: json['color']?.toString(),
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      closed: json['closed'] == true,
      kind: json['kind']?.toString(),
    );
  }
}

class TickTickColumn {
  final String id;
  final String projectId;
  final String name;
  final int sortOrder;

  const TickTickColumn({
    required this.id,
    required this.projectId,
    required this.name,
    this.sortOrder = 0,
  });

  factory TickTickColumn.fromJson(Map<String, dynamic> json) {
    return TickTickColumn(
      id: json['id']?.toString() ?? '',
      projectId: json['projectId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }
}

class TickTickChecklistItem {
  final String id;
  final String title;
  final int status; // 0 = active, 1/2 = completed
  final int sortOrder;

  const TickTickChecklistItem({
    required this.id,
    required this.title,
    this.status = 0,
    this.sortOrder = 0,
  });

  bool get isCompleted => status != 0;

  factory TickTickChecklistItem.fromJson(Map<String, dynamic> json) {
    return TickTickChecklistItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      status: (json['status'] as num?)?.toInt() ?? 0,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        if (id.isNotEmpty) 'id': id,
        'title': title,
        'status': status,
        'sortOrder': sortOrder,
      };
}

class TickTickTask {
  final String id;
  final String projectId;
  final String? columnId;
  final String title;
  final String content;
  final String desc;
  final bool isAllDay;
  final DateTime? startDate;
  final DateTime? dueDate;
  final List<String> reminders;
  final String? repeatFlag;
  final int priority;
  final int status; // 0 = normal, 2 = completed
  final int sortOrder;
  final List<String> tags;
  final List<TickTickChecklistItem> items;
  final String? etag;

  const TickTickTask({
    required this.id,
    required this.projectId,
    this.columnId,
    required this.title,
    this.content = '',
    this.desc = '',
    this.isAllDay = true,
    this.startDate,
    this.dueDate,
    this.reminders = const [],
    this.repeatFlag,
    this.priority = 0,
    this.status = 0,
    this.sortOrder = 0,
    this.tags = const [],
    this.items = const [],
    this.etag,
  });

  bool get isCompleted => status == 2;

  /// Effective notes combining TickTick's `content` (text task) or `desc` (checklist task).
  String get effectiveNotes {
    if (content.trim().isNotEmpty) return content;
    return desc;
  }

  factory TickTickTask.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    final rawTags = json['tags'] as List<dynamic>? ?? const [];
    final rawReminders = json['reminders'] as List<dynamic>? ?? const [];

    return TickTickTask(
      id: json['id']?.toString() ?? '',
      projectId: json['projectId']?.toString() ?? '',
      columnId: json['columnId']?.toString(),
      title: json['title']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      desc: json['desc']?.toString() ?? '',
      isAllDay: json['isAllDay'] != false,
      startDate: TickTickDateCodec.parse(json['startDate']?.toString()),
      dueDate: TickTickDateCodec.parse(json['dueDate']?.toString()),
      reminders: rawReminders.map((e) => e.toString()).toList(),
      repeatFlag: json['repeatFlag']?.toString(),
      priority: (json['priority'] as num?)?.toInt() ?? 0,
      status: (json['status'] as num?)?.toInt() ?? 0,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      tags: rawTags.map((e) => e.toString()).toList(),
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(TickTickChecklistItem.fromJson)
          .toList(),
      etag: json['etag']?.toString(),
    );
  }
}

class TickTickProjectData {
  final TickTickProject? project;
  final List<TickTickTask> tasks;
  final List<TickTickColumn> columns;

  const TickTickProjectData({
    this.project,
    this.tasks = const [],
    this.columns = const [],
  });

  factory TickTickProjectData.fromJson(Map<String, dynamic> json) {
    final rawProj = json['project'];
    final rawTasks = json['tasks'] as List<dynamic>? ?? const [];
    final rawCols = json['columns'] as List<dynamic>? ?? const [];
    return TickTickProjectData(
      project: rawProj is Map<String, dynamic>
          ? TickTickProject.fromJson(rawProj)
          : null,
      tasks: rawTasks
          .whereType<Map<String, dynamic>>()
          .map(TickTickTask.fromJson)
          .toList(),
      columns: rawCols
          .whereType<Map<String, dynamic>>()
          .map(TickTickColumn.fromJson)
          .toList(),
    );
  }
}

/// Converts TickTick Open API date strings like "2026-12-27T08:00:00.000+0000" to local DateTime and back.
class TickTickDateCodec {
  static DateTime? parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    // Normalize "+0000" -> "+00:00" so Dart DateTime.tryParse handles it reliably
    var normalized = raw.trim();
    final tzNoColon = RegExp(r'([+-]\d{2})(\d{2})$');
    if (tzNoColon.hasMatch(normalized)) {
      normalized = normalized.replaceFirstMapped(
        tzNoColon,
        (m) => '${m.group(1)}:${m.group(2)}',
      );
    }
    return DateTime.tryParse(normalized)?.toLocal();
  }

  static String formatUtc(DateTime localDt) {
    final utc = localDt.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)}'
        'T${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}+0000';
  }
}

/// Bidirectional converter between TickTick RRULE strings and Things [RecurrenceRule].
class TickTickRruleCodec {
  static const _wdToByDay = {
    DateTime.monday: 'MO',
    DateTime.tuesday: 'TU',
    DateTime.wednesday: 'WE',
    DateTime.thursday: 'TH',
    DateTime.friday: 'FR',
    DateTime.saturday: 'SA',
    DateTime.sunday: 'SU',
  };

  static const _byDayToWd = {
    'MO': DateTime.monday,
    'TU': DateTime.tuesday,
    'WE': DateTime.wednesday,
    'TH': DateTime.thursday,
    'FR': DateTime.friday,
    'SA': DateTime.saturday,
    'SU': DateTime.sunday,
  };

  static RecurrenceRule? fromRepeatFlag(String? flag) {
    if (flag == null || flag.trim().isEmpty) return null;
    final clean = flag.trim().replaceFirst(RegExp(r'^RRULE:'), '');
    final parts = <String, String>{};
    for (final kv in clean.split(';')) {
      final idx = kv.indexOf('=');
      if (idx > 0) {
        parts[kv.substring(0, idx).toUpperCase()] =
            kv.substring(idx + 1).toUpperCase();
      }
    }
    final freqStr = parts['FREQ'];
    final freq = switch (freqStr) {
      'DAILY' => RecurrenceFrequency.daily,
      'WEEKLY' => RecurrenceFrequency.weekly,
      'MONTHLY' => RecurrenceFrequency.monthly,
      'YEARLY' => RecurrenceFrequency.yearly,
      _ => null,
    };
    if (freq == null) return null;

    final interval = int.tryParse(parts['INTERVAL'] ?? '1') ?? 1;
    final weekdays = <int>[];
    if (parts['BYDAY'] != null) {
      for (final token in parts['BYDAY']!.split(',')) {
        final wd = _byDayToWd[token.trim()];
        if (wd != null) weekdays.add(wd);
      }
      weekdays.sort();
    }

    return RecurrenceRule(
      mode: RecurrenceMode.regularly,
      frequency: freq,
      interval: interval.clamp(1, 365),
      weekdays: weekdays,
    );
  }

  static String? toRepeatFlag(RecurrenceRule? rule) {
    if (rule == null) return null;
    final freq = switch (rule.frequency) {
      RecurrenceFrequency.daily => 'DAILY',
      RecurrenceFrequency.weekly => 'WEEKLY',
      RecurrenceFrequency.monthly => 'MONTHLY',
      RecurrenceFrequency.yearly => 'YEARLY',
    };
    final segs = <String>['FREQ=$freq', 'INTERVAL=${rule.interval}'];
    if (rule.frequency == RecurrenceFrequency.weekly &&
        rule.weekdays.isNotEmpty) {
      final days = rule.weekdays
          .map((w) => _wdToByDay[w])
          .whereType<String>()
          .join(',');
      if (days.isNotEmpty) segs.add('BYDAY=$days');
    }
    return 'RRULE:${segs.join(';')}';
  }
}
