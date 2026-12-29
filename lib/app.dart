import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/data/services/notification_service.dart';
import 'package:things_clone/data/services/platform_bridge_service.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/database_provider.dart';
import 'package:things_clone/providers/ticktick_providers.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/providers/vps_sync_providers.dart';
import 'package:things_clone/ui/screens/area_screen.dart';
import 'package:things_clone/ui/screens/home_screen.dart';
import 'package:things_clone/ui/screens/project_screen.dart';
import 'package:things_clone/ui/screens/smart_list_screen.dart';
import 'package:things_clone/ui/screens/upcoming_screen.dart';
import 'package:things_clone/ui/widgets/pull_to_quick_find.dart';
import 'package:things_clone/ui/widgets/quick_entry_todo_modal.dart';

class ThingsApp extends ConsumerStatefulWidget {
  const ThingsApp({super.key});

  @override
  ConsumerState<ThingsApp> createState() => _ThingsAppState();
}

class _ThingsAppState extends ConsumerState<ThingsApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  Timer? _midnightTimer;
  Timer? _reconcileDebounce;
  NotificationService? _notifService;
  PlatformBridgeService? _platformBridge;

  bool get _isMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRollover();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      ref.read(seedServiceProvider).seedIfEmpty();
      ref.read(themeModeProvider.notifier).loadSaved();
      ref.read(showCalendarEventsProvider.notifier).loadSaved();
      ref.read(reminderSettingsProvider.notifier).loadSaved();
      ref.read(vpsSyncProvider.notifier).loadSaved();
      ref.read(tickTickSyncProvider.notifier).loadSaved();

      final notif = ref.read(notificationServiceProvider);
      _notifService = notif;
      notif.setInteractionHandler(_handleNotificationInteraction);
      await notif.init();

      if (!mounted) return;
      final bridge = ref.read(platformBridgeProvider);
      _platformBridge = bridge;
      bridge.setExternalActionListener(_handleExternalAction);
      final initialAction = await bridge.consumeInitialLaunchAction();
      if (initialAction != null && mounted) {
        _handleExternalAction(initialAction);
      }

      _scheduleMobileSync();
    });
  }

  void _scheduleMidnightRollover() {
    _midnightTimer?.cancel();
    if (!_isMobilePlatform) return;
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1, 0, 0, 2);
    final delay = nextMidnight.difference(now);
    _midnightTimer = Timer(delay, () {
      if (!mounted) return;
      ref.read(currentDayProvider.notifier).refreshIfChanged();
      _scheduleMobileSync();
      _scheduleMidnightRollover();
    });
  }

  void _scheduleMobileSync() {
    if (!_isMobilePlatform || !mounted) return;
    _reconcileDebounce?.cancel();
    _reconcileDebounce = Timer(const Duration(milliseconds: 360), () async {
      if (!mounted) return;
      final allActive = ref
          .read(allTodosWithDetailsProvider)
          .where((t) => t.isActive)
          .toList();
      final todayList = ref.read(todayTodosProvider);
      final counts = ref.read(smartListCountsProvider);
      final settings = ref.read(reminderSettingsProvider);

      await ref.read(platformBridgeProvider).updateTodayWidget(
            todayTodos: todayList,
            urgentCount: counts.todayOverdueDeadlines,
          );
      await ref.read(notificationServiceProvider).reconcileAll(
            allActiveTodos: allActive,
            todayTodos: todayList,
            settings: settings,
          );
    });
  }

  void _showToast(String message) {
    _messengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleNotificationInteraction(
    NotificationInteraction interaction,
  ) async {
    if (!mounted) return;
    final actionId = interaction.actionId;
    final payload = interaction.payload;

    if (actionId == NotificationService.actionQuickAdd) {
      _openGlobalQuickAdd(forToday: true);
      return;
    }

    if (payload.startsWith('todo:')) {
      final todoId = payload.substring(5);
      final db = ref.read(appDatabaseProvider);
      final actions = ref.read(todoActionsProvider);
      final todo = await db.getTodoById(todoId);
      if (todo == null || todo.deletedAt != null) return;

      if (actionId == NotificationService.actionComplete) {
        if (todo.status == ItemStatus.active) {
          await actions.toggleTodoComplete(todo);
          _showToast('已完成：${todo.title.isEmpty ? "待办事项" : todo.title}');
        }
        return;
      }
      if (actionId == NotificationService.actionSnooze15m) {
        await actions.snoozeTodoMinutes(todoId, 15);
        _showToast('已推迟 15 分钟提醒');
        return;
      }
      if (actionId == NotificationService.actionSnoozeTomorrow) {
        await actions.snoozeTodoToTomorrow(todoId);
        _showToast('已推迟到明天提醒');
        return;
      }

      // Tapped notification body -> jump straight to todo & expand it
      await _navigateToTodo(todo);
      return;
    }

    if (payload == 'open_today') {
      _openTodayScreen();
    }
  }

  void _handleExternalAction(ExternalLaunchAction action) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      switch (action.type) {
        case ExternalActionType.quickAddInbox:
          _openGlobalQuickAdd(forToday: false);
          break;
        case ExternalActionType.quickAddToday:
          _openGlobalQuickAdd(forToday: true);
          break;
        case ExternalActionType.openToday:
          _openTodayScreen();
          break;
        case ExternalActionType.quickFind:
          _navKey.currentState?.push(buildQuickFindRoute());
          break;
        case ExternalActionType.openTodo:
          if (action.todoId != null) {
            final todo =
                await ref.read(appDatabaseProvider).getTodoById(action.todoId!);
            if (todo != null && todo.deletedAt == null) {
              await _navigateToTodo(todo);
              return;
            }
          }
          _openTodayScreen();
          break;
        case ExternalActionType.sharedText:
          final navCtx = _navKey.currentContext;
          if (navCtx != null && navCtx.mounted) {
            await showQuickEntryTodoModal(
              navCtx,
              initialTitle: action.sharedTitle ?? '',
              initialNotes: action.sharedNotes ?? '',
              initialSchedule: ScheduleType.inbox,
            );
          }
          break;
      }
    });
  }

  void _openGlobalQuickAdd({required bool forToday}) {
    final navCtx = _navKey.currentContext;
    if (navCtx == null || !navCtx.mounted) return;
    showQuickEntryTodoModal(
      navCtx,
      initialSchedule:
          forToday ? ScheduleType.scheduled : ScheduleType.inbox,
      initialStartDate: forToday ? ThingsDateUtils.today() : null,
    );
  }

  void _openTodayScreen() {
    final nav = _navKey.currentState;
    if (nav == null) return;
    nav.popUntil((route) => route.isFirst);
    nav.push(
      CupertinoPageRoute(
        builder: (_) => const SmartListScreen(type: SmartListType.today),
      ),
    );
  }

  Future<void> _navigateToTodo(Todo todo) async {
    final nav = _navKey.currentState;
    if (nav == null) return;

    ref.read(multiSelectProvider.notifier).exit();
    ref.read(expandedTodoIdProvider.notifier).expand(todo.id);

    nav.popUntil((route) => route.isFirst);
    if (todo.projectId != null) {
      nav.push(
        CupertinoPageRoute(
          builder: (_) => ProjectScreen(projectId: todo.projectId!),
        ),
      );
    } else if (todo.areaId != null) {
      nav.push(
        CupertinoPageRoute(
          builder: (_) => AreaScreen(areaId: todo.areaId!),
        ),
      );
    } else if (todo.scheduleType == ScheduleType.scheduled &&
        todo.startDate != null &&
        !ThingsDateUtils.isTodayOrPast(todo.startDate)) {
      nav.push(
        CupertinoPageRoute(builder: (_) => const UpcomingScreen()),
      );
    } else {
      final listType = switch (todo.scheduleType) {
        ScheduleType.inbox => SmartListType.inbox,
        ScheduleType.someday => SmartListType.someday,
        ScheduleType.anytime => SmartListType.anytime,
        ScheduleType.scheduled => SmartListType.today,
      };
      nav.push(
        CupertinoPageRoute(builder: (_) => SmartListScreen(type: listType)),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(currentDayProvider.notifier).refreshIfChanged();
      ref.read(calendarRefreshTickProvider.notifier).bump();
      final vps = ref.read(vpsSyncProvider);
      if (vps.isConnected && vps.config.autoSync) {
        ref.read(vpsSyncProvider.notifier).syncNow(silent: true);
      }
      final tt = ref.read(tickTickSyncProvider);
      if (tt.isConnected && tt.config.autoSync) {
        ref.read(tickTickSyncProvider.notifier).syncNow(silent: true);
      }
      _scheduleMobileSync();
      _scheduleMidnightRollover();
    }
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    _reconcileDebounce?.cancel();
    _notifService?.setInteractionHandler(null);
    _platformBridge?.setExternalActionListener(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    if (_isMobilePlatform) {
      ref.listen(allTodosWithDetailsProvider, (_, _) => _scheduleMobileSync());
      ref.listen(reminderSettingsProvider, (_, _) => _scheduleMobileSync());
    }

    return MaterialApp(
      navigatorKey: _navKey,
      scaffoldMessengerKey: _messengerKey,
      title: 'Things',
      debugShowCheckedModeBanner: false,
      theme: ThingsTheme.light(),
      darkTheme: ThingsTheme.dark(),
      themeMode: themeMode,
      builder: (ctx, child) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final overlay = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
          systemNavigationBarContrastEnforced: false,
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlay,
          child: child ?? const SizedBox.shrink(),
        );
      },
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
      locale: const Locale('zh', 'CN'),
      home: const HomeScreen(),
    );
  }
}
