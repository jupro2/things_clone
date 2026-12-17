import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:things_clone/app.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/providers/database_provider.dart';

void main() {
  testWidgets(
      'ThingsApp renders Home screen, Today/This Evening, and inline card',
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

    // Scroll back to top (moderate drag without triggering pull-to-Quick-Find) and tap into Today
    await tester.drag(find.byType(ListView).first, const Offset(0, 180));
    await tester.pumpAndSettle();
    await tester.tap(find.text('今天'));
    await tester.pumpAndSettle();

    // Verify Today + This Evening section renders
    expect(find.text('今晚'), findsOneWidget);

    // Tap a seeded todo to verify inline card expands with notes & checklist
    await tester.tap(find.text('点击这条待办，体验卡片原地展开编辑'));
    await tester.pumpAndSettle();
    expect(find.text('勾选这条子清单试试'), findsOneWidget);

    // Collapse inline card and test multi-select mode
    await tester.tap(find.byTooltip('收起'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('多选批量操作'));
    await tester.pumpAndSettle();
    expect(find.text('已选 0 项'), findsOneWidget);
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    // Test Magic Plus Button quick tap creates a new inline card
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    expect(find.text('新待办事项'), findsOneWidget);

    // Cleanly unmount & flush Drift stream-cleanup timers
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await db.close();
  });
}
