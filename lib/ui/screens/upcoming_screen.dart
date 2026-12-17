import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/widgets/calendar_events_banner.dart';
import 'package:things_clone/ui/widgets/drag_edge_scroller.dart';
import 'package:things_clone/ui/widgets/magic_plus_button.dart';
import 'package:things_clone/ui/widgets/pull_to_quick_find.dart';
import 'package:things_clone/ui/widgets/quick_add_fab.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';
import 'package:things_clone/ui/widgets/todo_row.dart';

/// Authentic Things 3 Upcoming (计划) agenda screen:
/// Shows the next 7 days day-by-day (with system calendar events + Magic Plus drop slots),
/// followed by future months.
class UpcomingScreen extends ConsumerStatefulWidget {
  const UpcomingScreen({super.key});

  @override
  ConsumerState<UpcomingScreen> createState() => _UpcomingScreenState();
}

class _UpcomingScreenState extends ConsumerState<UpcomingScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _addTodoForDate(DateTime date) async {
    final newId = await ref.read(todoActionsProvider).createTodo(
          scheduleType: ScheduleType.scheduled,
          startDate: date,
        );
    ref.read(expandedTodoIdProvider.notifier).expand(newId);
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final upcoming = ref.watch(upcomingTodosProvider);
    final today = ref.watch(currentDayProvider);

    final nextSevenDays = List.generate(
      7,
      (i) => today.add(Duration(days: i + 1)),
    );
    final cutoffDate = nextSevenDays.last;

    final futureByMonth = <String, List<TodoWithDetails>>{};
    for (final item in upcoming) {
      final d = ThingsDateUtils.dateOnly(item.todo.startDate!);
      if (d.isAfter(cutoffDate)) {
        final key = ThingsDateUtils.formatMonthHeader(d);
        (futureByMonth[key] ??= []).add(item);
      }
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        FocusScope.of(context).unfocus();
        ref.read(expandedTodoIdProvider.notifier).collapse();
      },
      child: Scaffold(
        backgroundColor: palette.listBg,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(CupertinoIcons.back),
            onPressed: () {
              ref.read(expandedTodoIdProvider.notifier).collapse();
              Navigator.of(context).pop();
            },
          ),
        ),
        floatingActionButton: QuickAddFab(
          enableMagicDrag: true,
          tooltip: '点按新建明天待办 · 拖动可放到任意日期',
          onPressed: () => _addTodoForDate(ThingsDateUtils.tomorrow()),
        ),
        body: DragEdgeAutoScroller(
          controller: _scrollController,
          child: PullToQuickFindWrapper(
            child: ListView(
              controller: _scrollController,
              physics: PullToQuickFindWrapper.physics,
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                  child: Row(
                    children: [
                      const ThingsSmartListIcon(
                        type: SmartListType.upcoming,
                        size: 28,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '计划',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),

                for (final day in nextSevenDays) ...[
                  _UpcomingDayBlock(
                    date: day,
                    items: upcoming
                        .where(
                          (t) => ThingsDateUtils.isSameDay(t.todo.startDate, day),
                        )
                        .toList(),
                    onQuickAdd: () => _addTodoForDate(day),
                  ),
                ],

                for (final entry in futureByMonth.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 22, 18, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.key,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Divider(height: 0.7, color: palette.divider),
                      ],
                    ),
                  ),
                  for (final item in entry.value)
                    TodoRow(
                      key: ValueKey(item.todo.id),
                      item: item,
                      showContextLabel: true,
                      showScheduleBadge: true,
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpcomingDayBlock extends StatelessWidget {
  final DateTime date;
  final List<TodoWithDetails> items;
  final VoidCallback onQuickAdd;

  const _UpcomingDayBlock({
    required this.date,
    required this.items,
    required this.onQuickAdd,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final isTomorrow = ThingsDateUtils.isTomorrow(date);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 10, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isTomorrow
                    ? '明天 · ${ThingsDateUtils.weekdayShortZh(date.weekday)}'
                    : '${date.month}月 · ${ThingsDateUtils.weekdayShortZh(date.weekday)}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: '添加待办到这一天',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.add_rounded,
                  size: 19,
                  color: palette.textMuted,
                ),
                onPressed: onQuickAdd,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Divider(height: 0.7, color: palette.divider),
        ),
        CalendarDayEventsBox(day: date),
        if (items.isEmpty)
          MagicPlusDropSlot(
            isExpandedEmptyZone: true,
            label: '松手安排在 ${ThingsDateUtils.formatShortDate(date)}',
            onDrop: onQuickAdd,
          )
        else ...[
          for (final item in items)
            TodoRow(
              key: ValueKey(item.todo.id),
              item: item,
              showContextLabel: true,
            ),
          MagicPlusDropSlot(
            label: '松手添加到 ${ThingsDateUtils.formatShortDate(date)}',
            onDrop: onQuickAdd,
          ),
        ],
        if (items.isEmpty) const SizedBox(height: 6),
      ],
    );
  }
}
