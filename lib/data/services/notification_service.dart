import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/data/services/platform_bridge_service.dart';
import 'package:things_clone/data/services/settings_storage.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class NotificationInteraction {
  final String payload;
  final String? actionId;

  const NotificationInteraction({
    required this.payload,
    this.actionId,
  });
}

class NotificationService {
  static const String actionComplete = 'complete';
  static const String actionSnooze15m = 'snooze_15m';
  static const String actionSnoozeTomorrow = 'snooze_tomorrow';
  static const String actionQuickAdd = 'quick_add_today';

  static const int _persistentTodayNotificationId = 700001;
  static const int _testInstantNotificationId = 700002;
  static const int _testDelayedNotificationId = 700003;
  static const int _morningDigestBaseId = 710000;
  static const int _eveningDigestBaseId = 720000;

  static const Color _thingsBlue = Color(0xFF2B7BF6);

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final PlatformBridgeService? platformBridge;

  bool _initialized = false;
  bool _strongModePreferred = true;
  void Function(NotificationInteraction interaction)? _interactionHandler;
  NotificationInteraction? _pendingColdStartInteraction;

  NotificationService({this.platformBridge});

  bool get _isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  void setInteractionHandler(
    void Function(NotificationInteraction interaction)? handler,
  ) {
    _interactionHandler = handler;
    if (handler != null && _pendingColdStartInteraction != null) {
      final pending = _pendingColdStartInteraction!;
      _pendingColdStartInteraction = null;
      handler(pending);
    }
  }

  Future<void> init() async {
    if (_initialized || !_isSupported) return;
    try {
      tz_data.initializeTimeZones();
      await _configureLocalTimezone();

      const androidSettings =
          AndroidInitializationSettings('ic_stat_things');
      const initSettings = InitializationSettings(android: androidSettings);
      await _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: _handleNotificationResponse,
      );

      if (Platform.isAndroid) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
        try {
          await androidPlugin?.requestExactAlarmsPermission();
        } catch (_) {}
      }

      // Check if app was cold-started by tapping a notification or action button
      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchDetails?.notificationResponse != null) {
        _dispatchResponse(launchDetails!.notificationResponse!);
      }

      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService init skipped: $e');
    }
  }

  Future<void> _configureLocalTimezone() async {
    try {
      final tzName = await platformBridge?.getLocalTimezone();
      if (tzName != null && tzName.isNotEmpty) {
        tz.setLocalLocation(tz.getLocation(tzName));
        return;
      }
    } catch (_) {}

    // Fallback for common offsets (e.g. UTC+8 -> Asia/Shanghai)
    final offsetHours = DateTime.now().timeZoneOffset.inHours;
    if (offsetHours == 8) {
      try {
        tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));
      } catch (_) {}
    }
  }

  void _handleNotificationResponse(NotificationResponse response) {
    _dispatchResponse(response);
  }

  void _dispatchResponse(NotificationResponse response) {
    final payload = response.payload ?? '';
    if (payload.isEmpty && (response.actionId?.isEmpty ?? true)) return;
    final interaction = NotificationInteraction(
      payload: payload,
      actionId: response.actionId,
    );
    if (_interactionHandler != null) {
      _interactionHandler!(interaction);
    } else {
      _pendingColdStartInteraction = interaction;
    }
  }

  int _idFromUuid(String todoId) => (todoId.hashCode & 0x3fffffff) + 1000;
  int _deadlineDayOfId(String todoId) =>
      ((todoId.hashCode ^ 0x15a5a5) & 0x2fffffff) + 800000;
  int _deadlineEveId(String todoId) =>
      ((todoId.hashCode ^ 0x2b4b4b) & 0x2fffffff) + 1600000;

  Future<void> requestPermissions() async {
    if (!_isSupported) return;
    if (!_initialized) await init();
    if (!Platform.isAndroid) return;
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    try {
      await androidPlugin?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  String _composeRichBody({
    String? notes,
    List<ChecklistItem> checklist = const [],
    String? contextLabel,
    DateTime? deadline,
  }) {
    final lines = <String>[];
    if (contextLabel != null && contextLabel.trim().isNotEmpty) {
      lines.add('归属：$contextLabel');
    }
    if (deadline != null) {
      lines.add('截止：${ThingsDateUtils.formatDeadlineBadge(deadline)}');
    }
    if (notes != null && notes.trim().isNotEmpty) {
      lines.add(notes.trim());
    }
    final remaining = checklist.where((c) => !c.isCompleted).toList();
    if (remaining.isNotEmpty) {
      for (final c in remaining.take(4)) {
        lines.add('☐ ${c.title}');
      }
      if (remaining.length > 4) {
        lines.add('…还有 ${remaining.length - 4} 项子清单');
      }
    }
    return lines.isEmpty ? '点击查看或直接标记完成' : lines.join('\n');
  }

  NotificationDetails _buildTaskNotificationDetails({
    required String title,
    required String richBody,
    String? subText,
  }) {
    final androidDetails = AndroidNotificationDetails(
      'things_strong_reminders_v2',
      '待办强提醒',
      channelDescription: 'Things 待办事项准点强提醒（支持横幅快捷完成与推迟）',
      icon: 'ic_stat_things',
      color: _thingsBlue,
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.reminder,
      visibility: NotificationVisibility.public,
      subText: subText,
      styleInformation: BigTextStyleInformation(
        richBody,
        contentTitle: title,
        summaryText: subText,
      ),
      actions: const <AndroidNotificationAction>[
        AndroidNotificationAction(
          actionComplete,
          '✓ 完成',
          showsUserInterface: true,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          actionSnooze15m,
          '推迟15分钟',
          showsUserInterface: true,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          actionSnoozeTomorrow,
          '推迟到明天',
          showsUserInterface: true,
          cancelNotification: true,
        ),
      ],
    );
    return NotificationDetails(android: androidDetails);
  }

  Future<void> _zonedScheduleResilient({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required NotificationDetails details,
    required bool useStrongAlarm,
    String? payload,
  }) async {
    final scheduledDate = tz.TZDateTime.from(when, tz.local);
    final preferredMode = useStrongAlarm
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.exactAllowWhileIdle;

    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: preferredMode,
        payload: payload,
      );
    } catch (_) {
      // Fallback if SCHEDULE_EXACT_ALARM was revoked by user in system settings
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
        );
      } catch (e) {
        debugPrint('Fallback schedule failed: $e');
      }
    }
  }

  Future<void> scheduleTodoReminder({
    required String todoId,
    required String title,
    required DateTime reminderTime,
    String? body,
    List<ChecklistItem> checklist = const [],
    String? contextLabel,
    DateTime? deadline,
  }) async {
    if (!_isSupported) return;
    if (!_initialized) await init();
    if (!_initialized) return;

    final now = DateTime.now();
    if (!reminderTime.isAfter(now)) {
      await cancelTodoReminder(todoId);
      return;
    }

    final safeTitle = title.trim().isNotEmpty ? title.trim() : '待办提醒';
    final richBody = _composeRichBody(
      notes: body,
      checklist: checklist,
      contextLabel: contextLabel,
      deadline: deadline,
    );
    final details = _buildTaskNotificationDetails(
      title: safeTitle,
      richBody: richBody,
      subText: ThingsDateUtils.formatTime(reminderTime),
    );

    await _zonedScheduleResilient(
      id: _idFromUuid(todoId),
      title: safeTitle,
      body: richBody.split('\n').first,
      when: reminderTime,
      details: details,
      useStrongAlarm: _strongModePreferred,
      payload: 'todo:$todoId',
    );
  }

  Future<void> cancelTodoReminder(String todoId) async {
    if (!_isSupported || !_initialized) return;
    try {
      await _plugin.cancel(id: _idFromUuid(todoId));
      await _plugin.cancel(id: _deadlineDayOfId(todoId));
      await _plugin.cancel(id: _deadlineEveId(todoId));
    } catch (e) {
      debugPrint('Failed to cancel reminder: $e');
    }
  }

  /// Reconciles all task reminders, deadline alerts, morning/evening briefings,
  /// and the optional persistent Today status-bar pin.
  Future<void> reconcileAll({
    required List<TodoWithDetails> allActiveTodos,
    required List<TodoWithDetails> todayTodos,
    required ReminderSettings settings,
  }) async {
    _strongModePreferred = settings.strongAlarmMode;
    if (!_isSupported) return;
    if (!_initialized) await init();
    if (!_initialized) return;

    try {
      await _plugin.cancelAllPendingNotifications();
    } catch (_) {}

    final now = DateTime.now();
    final today = ThingsDateUtils.today();

    // 1. Schedule individual timed reminders & deadline alerts
    for (final item in allActiveTodos) {
      final t = item.todo;
      if (t.scheduleType == ScheduleType.scheduled &&
          t.reminderTime != null &&
          t.reminderTime!.isAfter(now)) {
        await scheduleTodoReminder(
          todoId: t.id,
          title: t.title,
          reminderTime: t.reminderTime!,
          body: t.notes,
          checklist: item.checklist,
          contextLabel: item.contextLabel,
          deadline: t.deadline,
        );
      }

      // Deadline proactive alerts (day-before 20:00 + due-day 09:00)
      if (settings.deadlineAlertEnabled && t.deadline != null) {
        final dueDay = ThingsDateUtils.dateOnly(t.deadline!);
        final dueMorning = DateTime(
          dueDay.year,
          dueDay.month,
          dueDay.day,
          9,
          0,
        );
        final sameMorningAsReminder = t.reminderTime != null &&
            (t.reminderTime!.difference(dueMorning).inMinutes).abs() < 60;
        if (dueMorning.isAfter(now) && !sameMorningAsReminder) {
          final safeTitle =
              '今日截止：${t.title.trim().isEmpty ? '无标题待办' : t.title.trim()}';
          final richBody = _composeRichBody(
            notes: t.notes,
            checklist: item.checklist,
            contextLabel: item.contextLabel,
          );
          await _zonedScheduleResilient(
            id: _deadlineDayOfId(t.id),
            title: safeTitle,
            body: richBody.split('\n').first,
            when: dueMorning,
            details: _buildTaskNotificationDetails(
              title: safeTitle,
              richBody: richBody,
              subText: '截止日期预警',
            ),
            useStrongAlarm: settings.strongAlarmMode,
            payload: 'todo:${t.id}',
          );
        }

        final eveAlert = dueDay
            .subtract(const Duration(days: 1))
            .add(const Duration(hours: 20));
        if (eveAlert.isAfter(now)) {
          final safeTitle =
              '明天截止：${t.title.trim().isEmpty ? '无标题待办' : t.title.trim()}';
          final richBody = _composeRichBody(
            notes: t.notes,
            checklist: item.checklist,
            contextLabel: item.contextLabel,
          );
          await _zonedScheduleResilient(
            id: _deadlineEveId(t.id),
            title: safeTitle,
            body: '请留意明日截止事项',
            when: eveAlert,
            details: _buildTaskNotificationDetails(
              title: safeTitle,
              richBody: richBody,
              subText: '明日截止提醒',
            ),
            useStrongAlarm: false,
            payload: 'todo:${t.id}',
          );
        }
      }
    }

    // 2. Schedule next 7 days of Morning Briefings & Evening ("今晚") Reminders
    for (int offset = 0; offset < 7; offset++) {
      final targetDay = today.add(Duration(days: offset));

      final dayTasks = allActiveTodos.where((item) {
        final t = item.todo;
        final scheduledOnOrBefore = offset == 0
            ? item.isScheduledForTodayOrPast
            : (t.scheduleType == ScheduleType.scheduled &&
                t.startDate != null &&
                ThingsDateUtils.isSameDay(t.startDate, targetDay));
        final dueOnDay = t.deadline != null &&
            (offset == 0
                ? ThingsDateUtils.isTodayOrPast(t.deadline)
                : ThingsDateUtils.isSameDay(t.deadline, targetDay));
        return scheduledOnOrBefore || dueOnDay;
      }).toList();

      if (settings.morningBriefingEnabled && dayTasks.isNotEmpty) {
        final morningWhen = DateTime(
          targetDay.year,
          targetDay.month,
          targetDay.day,
          settings.morningHour,
          settings.morningMinute,
        );
        if (morningWhen.isAfter(now)) {
          final urgentCnt = dayTasks
              .where((e) =>
                  e.todo.deadline != null &&
                  !ThingsDateUtils.dateOnly(e.todo.deadline!)
                      .isAfter(targetDay))
              .length;
          final header = urgentCnt > 0
              ? '今日简报 · ${dayTasks.length} 项待办（$urgentCnt 项截止）'
              : '今日简报 · 今天有 ${dayTasks.length} 项待办';
          final preview = dayTasks
              .take(5)
              .map((e) =>
                  '• ${e.todo.title.trim().isEmpty ? '无标题待办' : e.todo.title.trim()}')
              .join('\n');
          await _zonedScheduleResilient(
            id: _morningDigestBaseId + offset,
            title: header,
            body: dayTasks.first.todo.title.trim().isEmpty
                ? '点击打开「今天」开始规划'
                : '首项：${dayTasks.first.todo.title.trim()}',
            when: morningWhen,
            details: _buildDigestDetails(title: header, bigText: preview),
            useStrongAlarm: false,
            payload: 'open_today',
          );
        }
      }

      final eveningTasks =
          dayTasks.where((item) => item.todo.isEvening).toList();
      if (settings.eveningBriefingEnabled && eveningTasks.isNotEmpty) {
        final eveningWhen = DateTime(
          targetDay.year,
          targetDay.month,
          targetDay.day,
          settings.eveningHour,
          settings.eveningMinute,
        );
        if (eveningWhen.isAfter(now)) {
          final header = '今晚待办 · 共 ${eveningTasks.length} 项晚间安排';
          final preview = eveningTasks
              .take(5)
              .map((e) =>
                  '☾ ${e.todo.title.trim().isEmpty ? '无标题待办' : e.todo.title.trim()}')
              .join('\n');
          await _zonedScheduleResilient(
            id: _eveningDigestBaseId + offset,
            title: header,
            body: eveningTasks.first.todo.title.trim(),
            when: eveningWhen,
            details: _buildDigestDetails(title: header, bigText: preview),
            useStrongAlarm: false,
            payload: 'open_today',
          );
        }
      }
    }

    // 3. Update or clear Persistent Today Status-Bar Pin
    await _updatePersistentTodayPin(
      enabled: settings.persistentTodayBarEnabled,
      todayTodos: todayTodos,
    );
  }

  NotificationDetails _buildDigestDetails({
    required String title,
    required String bigText,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'things_daily_briefings',
        '每日简报与晚间提醒',
        channelDescription: '早间今日待办简报与今晚安排提醒',
        icon: 'ic_stat_things',
        color: _thingsBlue,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        styleInformation: BigTextStyleInformation(
          bigText,
          contentTitle: title,
        ),
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            actionQuickAdd,
            '+ 新建待办',
            showsUserInterface: true,
            cancelNotification: false,
          ),
        ],
      ),
    );
  }

  Future<void> _updatePersistentTodayPin({
    required bool enabled,
    required List<TodoWithDetails> todayTodos,
  }) async {
    if (!enabled) {
      try {
        await _plugin.cancel(id: _persistentTodayNotificationId);
      } catch (_) {}
      return;
    }

    final count = todayTodos.length;
    final urgentCount = todayTodos
        .where((t) =>
            t.todo.deadline != null &&
            ThingsDateUtils.isDeadlineUrgent(t.todo.deadline!))
        .length;

    final title = count == 0
        ? '今天待办已全部完成'
        : (urgentCount > 0
            ? '今天剩余 $count 项待办 · $urgentCount 项紧急截止'
            : '今天剩余 $count 项待办');

    final lines = count == 0
        ? '轻触打开 Things 或点击下方按钮快速记录新想法'
        : todayTodos
            .take(5)
            .map((e) =>
                '${e.todo.isEvening ? "☾" : "☐"} ${e.todo.title.trim().isEmpty ? "无标题待办" : e.todo.title.trim()}')
            .join('\n');

    final androidDetails = AndroidNotificationDetails(
      'things_persistent_today',
      '今日待办常驻栏',
      channelDescription: '在下拉通知栏静默常驻展示「今天」剩余任务进度',
      icon: 'ic_stat_things',
      color: _thingsBlue,
      importance: Importance.low,
      priority: Priority.low,
      ongoing: true,
      autoCancel: false,
      silent: true,
      playSound: false,
      enableVibration: false,
      onlyAlertOnce: true,
      showWhen: false,
      visibility: NotificationVisibility.public,
      styleInformation: BigTextStyleInformation(
        lines,
        contentTitle: title,
      ),
      actions: const <AndroidNotificationAction>[
        AndroidNotificationAction(
          actionQuickAdd,
          '+ 新建今日待办',
          showsUserInterface: true,
          cancelNotification: false,
        ),
      ],
    );

    try {
      await _plugin.show(
        id: _persistentTodayNotificationId,
        title: title,
        body: lines.split('\n').first,
        notificationDetails: NotificationDetails(android: androidDetails),
        payload: 'open_today',
      );
    } catch (e) {
      debugPrint('Persistent Today bar skipped: $e');
    }
  }

  /// Sends an immediate interactive test notification + schedules a 5-second exact alarm
  /// so users can verify banner, sound, lockscreen & Doze delivery right away.
  Future<void> sendInteractiveTestNotification({
    bool delayedFiveSeconds = false,
  }) async {
    if (!_isSupported) return;
    if (!_initialized) await init();
    if (!_initialized) return;

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'things_strong_reminders_v2',
        '待办强提醒',
        channelDescription: 'Things 待办事项准点强提醒（支持横幅快捷完成与推迟）',
        icon: 'ic_stat_things',
        color: _thingsBlue,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        styleInformation: const BigTextStyleInformation(
          '如果你看到了这条横幅与提示音，说明通知通道已正常工作！\n你也可以锁屏等待 5 秒测试后台准点唤醒。',
          contentTitle: 'Things 强力提醒测试成功',
          summaryText: '提醒自检',
        ),
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            actionQuickAdd,
            '+ 新建待办',
            showsUserInterface: true,
            cancelNotification: true,
          ),
        ],
      ),
    );

    if (delayedFiveSeconds) {
      await _zonedScheduleResilient(
        id: _testDelayedNotificationId,
        title: 'Things 5秒锁屏准点唤醒测试',
        body: '精确闹钟通道工作正常，后台与锁屏也能准时响起！',
        when: DateTime.now().add(const Duration(seconds: 5)),
        details: details,
        useStrongAlarm: _strongModePreferred,
        payload: 'open_today',
      );
    } else {
      await _plugin.show(
        id: _testInstantNotificationId,
        title: 'Things 强力提醒测试成功',
        body: '横幅、单色图标与快捷按钮均已就绪！',
        notificationDetails: details,
        payload: 'open_today',
      );
    }
  }
}
