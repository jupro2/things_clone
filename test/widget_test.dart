import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:things_clone/app.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/services/platform_bridge_service.dart';
import 'package:things_clone/providers/database_provider.dart';
import 'package:things_clone/ui/screens/settings_screen.dart';
import 'package:things_clone/ui/widgets/pull_to_quick_find.dart';
import 'package:things_clone/ui/widgets/quick_entry_todo_modal.dart';

void main() {
  testWidgets(
      'ThingsApp renders Home screen, Today/This Evening, inline card, and floating Quick Entry modal',
      (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: const ThingsApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify all 7 smart lists render on Home
    expect(find.text('收件箱'), findsOneWidget);
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('计划'), findsOneWidget);
    expect(find.text('随时'), findsOneWidget);
    expect(find.text('某天'), findsOneWidget);
    expect(find.text('日志簿'), findsOneWidget);
    expect(find.text('废纸篓'), findsOneWidget);

    // Scroll down to verify seeded Areas/Projects and "+ 新建列表"
    await tester.scrollUntilVisible(
      find.text('新建列表'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('新建列表'), findsOneWidget);

    // Scroll back to top (if scrolled) without over-pulling, then tap into Today
    await tester.scrollUntilVisible(
      find.text('今天'),
      -120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('今天'));
    await tester.pumpAndSettle();

    // Verify Today + This Evening section renders
    expect(find.text('今晚'), findsOneWidget);

    // Tap a seeded todo to verify inline card expands with notes & editable checklist
    await tester.tap(find.text('点击这条待办，体验卡片原地展开编辑'));
    await tester.pumpAndSettle();
    expect(find.text('勾选这条子清单试试'), findsOneWidget);

    // Verify system back gesture (maybePop) collapses expanded inline card instead of exiting Today screen
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    await nav.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('今晚'), findsOneWidget);
    expect(find.byTooltip('收起'), findsNothing);

    // Test multi-select mode
    await tester.tap(find.byTooltip('多选批量操作'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 项'), findsOneWidget);
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    // Tap '+' FAB -> opens Things 3 floating Quick Entry modal
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    expect(find.text('新待办事项'), findsOneWidget);
    expect(find.text('保存'), findsOneWidget);

    // Type a new todo in the floating card and save it
    await tester.enterText(
      find.widgetWithText(TextField, '新待办事项'),
      '测试浮动新建卡片',
    );
    await tester.pump();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    // Verify modal closed and the new todo appears in Today
    expect(find.text('测试浮动新建卡片'), findsOneWidget);

    // Cleanly unmount & flush Drift stream-cleanup timers
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await db.close();
  });

  testWidgets(
      'PullToQuickFindWrapper triggers on pull-down release and cancels if pushed back up',
      (tester) async {
    int triggeredCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PullToQuickFindWrapper(
            onTriggered: () => triggeredCount++,
            child: ListView(
              physics: PullToQuickFindWrapper.physics,
              children: const [
                SizedBox(height: 1200, child: Text('Top Item')),
              ],
            ),
          ),
        ),
      ),
    );

    // 1. Pull down past arm threshold, then release -> should trigger once
    final gesture1 = await tester.startGesture(const Offset(200, 150));
    for (int i = 0; i < 12; i++) {
      await gesture1.moveBy(const Offset(0, 22));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('松手打开快速查找'), findsOneWidget);

    await gesture1.up();
    await tester.pumpAndSettle();
    expect(triggeredCount, 1);

    // 2. Pull down past arm threshold, then deliberately push back up before release -> must NOT trigger
    final gesture2 = await tester.startGesture(const Offset(200, 150));
    for (int i = 0; i < 12; i++) {
      await gesture2.moveBy(const Offset(0, 22));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('松手打开快速查找'), findsOneWidget);

    for (int i = 0; i < 12; i++) {
      await gesture2.moveBy(const Offset(0, -24));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture2.up();
    await tester.pumpAndSettle();
    expect(triggeredCount, 1);
  });

  testWidgets(
      'SettingsScreen renders Reminder Center and QuickEntry pre-fills shared text',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());

    // Verify Android share payload parsing
    final parsed = ExternalLaunchAction.fromMap({
      'type': 'shared_text',
      'title': '深度好文标题',
      'notes': 'https://example.com/article',
    });
    expect(parsed?.type, ExternalActionType.sharedText);
    expect(parsed?.sharedTitle, '深度好文标题');
    expect(parsed?.sharedNotes, 'https://example.com/article');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Column(
                children: [
                  ElevatedButton(
                    onPressed: () => showQuickEntryTodoModal(
                      ctx,
                      initialTitle: parsed!.sharedTitle!,
                      initialNotes: parsed.sharedNotes!,
                    ),
                    child: const Text('打开分享弹窗'),
                  ),
                  const Expanded(child: SettingsScreen()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('通知与强提醒中心'), findsOneWidget);
    expect(find.text('闹钟级准点强提醒'), findsOneWidget);

    await tester.tap(find.text('打开分享弹窗'));
    await tester.pumpAndSettle();
    expect(find.text('深度好文标题'), findsOneWidget);
    expect(find.text('https://example.com/article'), findsOneWidget);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final saved = await db.select(db.todos).get();
    expect(saved.any((t) => t.title == '深度好文标题'), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await db.close();
  });
}
