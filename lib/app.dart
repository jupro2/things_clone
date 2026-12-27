import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/providers/database_provider.dart';
import 'package:things_clone/providers/ticktick_providers.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/screens/home_screen.dart';

class ThingsApp extends ConsumerStatefulWidget {
  const ThingsApp({super.key});

  @override
  ConsumerState<ThingsApp> createState() => _ThingsAppState();
}

class _ThingsAppState extends ConsumerState<ThingsApp>
    with WidgetsBindingObserver {
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRollover();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(seedServiceProvider).seedIfEmpty();
      ref.read(themeModeProvider.notifier).loadSaved();
      ref.read(showCalendarEventsProvider.notifier).loadSaved();
      ref.read(tickTickSyncProvider.notifier).loadSaved();
      ref.read(notificationServiceProvider).init();
    });
  }

  void _scheduleMidnightRollover() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1, 0, 0, 2);
    final delay = nextMidnight.difference(now);
    _midnightTimer = Timer(delay, () {
      if (!mounted) return;
      ref.read(currentDayProvider.notifier).refreshIfChanged();
      _scheduleMidnightRollover();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(currentDayProvider.notifier).refreshIfChanged();
      ref.read(calendarRefreshTickProvider.notifier).bump();
      final tt = ref.read(tickTickSyncProvider);
      if (tt.isConnected && tt.config.autoSync) {
        ref.read(tickTickSyncProvider.notifier).syncNow(silent: true);
      }
      _scheduleMidnightRollover();
    }
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'Things',
      debugShowCheckedModeBanner: false,
      theme: ThingsTheme.light(),
      darkTheme: ThingsTheme.dark(),
      themeMode: themeMode,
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
