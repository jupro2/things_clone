import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  bool get _isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> init() async {
    if (_initialized || !_isSupported) return;
    try {
      tz.initializeTimeZones();
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);
      await _plugin.initialize(settings: initSettings);

      if (Platform.isAndroid) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
      }
      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService init skipped: $e');
    }
  }

  int _idFromUuid(String todoId) => todoId.hashCode & 0x7fffffff;

  Future<void> scheduleTodoReminder({
    required String todoId,
    required String title,
    required DateTime reminderTime,
    String? body,
  }) async {
    if (!_isSupported) return;
    if (!_initialized) await init();
    if (!_initialized) return;

    final now = DateTime.now();
    if (!reminderTime.isAfter(now)) return;

    try {
      final scheduledDate = tz.TZDateTime.from(reminderTime, tz.local);
      const androidDetails = AndroidNotificationDetails(
        'things_reminders',
        '待办提醒',
        channelDescription: 'Things 待办事项定时提醒',
        importance: Importance.high,
        priority: Priority.high,
      );
      const details = NotificationDetails(android: androidDetails);

      await _plugin.zonedSchedule(
        id: _idFromUuid(todoId),
        title: title,
        body: (body != null && body.trim().isNotEmpty) ? body : '来自 Things 的提醒',
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('Failed to schedule reminder: $e');
    }
  }

  Future<void> cancelTodoReminder(String todoId) async {
    if (!_isSupported || !_initialized) return;
    try {
      await _plugin.cancel(id: _idFromUuid(todoId));
    } catch (e) {
      debugPrint('Failed to cancel reminder: $e');
    }
  }
}
