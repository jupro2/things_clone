import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/models/view_models.dart';

class ReminderDiagnostics {
  final bool notificationsEnabled;
  final bool exactAlarmsAllowed;
  final bool ignoringBatteryOptimizations;

  const ReminderDiagnostics({
    this.notificationsEnabled = true,
    this.exactAlarmsAllowed = true,
    this.ignoringBatteryOptimizations = true,
  });

  bool get allHealthy =>
      notificationsEnabled &&
      exactAlarmsAllowed &&
      ignoringBatteryOptimizations;
}

enum ExternalActionType {
  quickAddInbox,
  quickAddToday,
  openToday,
  quickFind,
  openTodo,
  sharedText,
}

class ExternalLaunchAction {
  final ExternalActionType type;
  final String? todoId;
  final String? sharedTitle;
  final String? sharedNotes;

  const ExternalLaunchAction({
    required this.type,
    this.todoId,
    this.sharedTitle,
    this.sharedNotes,
  });

  static ExternalLaunchAction? fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) return null;
    final typeStr = raw['type'] as String?;
    switch (typeStr) {
      case 'quick_add':
        final target = raw['target'] as String?;
        return ExternalLaunchAction(
          type: target == 'today'
              ? ExternalActionType.quickAddToday
              : ExternalActionType.quickAddInbox,
        );
      case 'open_today':
        return const ExternalLaunchAction(type: ExternalActionType.openToday);
      case 'quick_find':
        return const ExternalLaunchAction(type: ExternalActionType.quickFind);
      case 'open_todo':
        return ExternalLaunchAction(
          type: ExternalActionType.openTodo,
          todoId: raw['todoId'] as String?,
        );
      case 'shared_text':
        return ExternalLaunchAction(
          type: ExternalActionType.sharedText,
          sharedTitle: raw['title'] as String?,
          sharedNotes: raw['notes'] as String?,
        );
      default:
        return null;
    }
  }
}

class PlatformBridgeService {
  static const MethodChannel _channel =
      MethodChannel('com.local.things_clone/platform');

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  void Function(ExternalLaunchAction action)? _onExternalAction;

  PlatformBridgeService() {
    if (_isAndroid) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onExternalAction') {
          final raw = call.arguments as Map<Object?, Object?>?;
          final parsed = ExternalLaunchAction.fromMap(raw);
          if (parsed != null) {
            _onExternalAction?.call(parsed);
          }
        }
      });
    }
  }

  void setExternalActionListener(
    void Function(ExternalLaunchAction action)? listener,
  ) {
    _onExternalAction = listener;
  }

  Future<String?> getLocalTimezone() async {
    if (!_isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('getLocalTimezone');
    } catch (_) {
      return null;
    }
  }

  Future<ReminderDiagnostics> getReminderDiagnostics() async {
    if (!_isAndroid) return const ReminderDiagnostics();
    try {
      final raw = await _channel
          .invokeMapMethod<String, dynamic>('getReminderDiagnostics');
      if (raw == null) return const ReminderDiagnostics();
      return ReminderDiagnostics(
        notificationsEnabled: raw['notificationsEnabled'] as bool? ?? true,
        exactAlarmsAllowed: raw['exactAlarmsAllowed'] as bool? ?? true,
        ignoringBatteryOptimizations:
            raw['ignoringBatteryOptimizations'] as bool? ?? true,
      );
    } catch (_) {
      return const ReminderDiagnostics();
    }
  }

  Future<void> openNotificationSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openNotificationSettings');
    } catch (_) {}
  }

  Future<void> openExactAlarmSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openExactAlarmSettings');
    } catch (_) {}
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('requestIgnoreBatteryOptimizations');
    } catch (_) {}
  }

  Future<ExternalLaunchAction?> consumeInitialLaunchAction() async {
    if (!_isAndroid) return null;
    try {
      final raw = await _channel
          .invokeMapMethod<Object?, Object?>('consumeInitialLaunchAction');
      return ExternalLaunchAction.fromMap(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> updateTodayWidget({
    required List<TodoWithDetails> todayTodos,
    required int urgentCount,
  }) async {
    if (!_isAndroid) return;
    try {
      final items = todayTodos.take(5).map((item) {
        final t = item.todo;
        final isUrgent =
            t.deadline != null && ThingsDateUtils.isDeadlineUrgent(t.deadline!);
        String meta = '';
        if (isUrgent && t.deadline != null) {
          meta = ThingsDateUtils.formatDeadlineBadge(t.deadline!);
        } else if (t.reminderTime != null) {
          meta = ThingsDateUtils.formatTime(t.reminderTime!);
        } else if (t.isEvening) {
          meta = '今晚';
        } else if (item.contextLabel != null) {
          meta = item.contextLabel!;
        }
        return {
          'id': t.id,
          'title': t.title.trim().isEmpty ? '无标题待办' : t.title.trim(),
          'meta': meta,
          'urgent': isUrgent,
        };
      }).toList();

      final payload = jsonEncode({
        'totalCount': todayTodos.length,
        'urgentCount': urgentCount,
        'items': items,
      });

      await _channel.invokeMethod<void>(
        'updateTodayWidget',
        {'payloadJson': payload},
      );
    } catch (_) {}
  }
}
