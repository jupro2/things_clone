import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/services/calendar_service.dart';
import 'package:things_clone/providers/calendar_providers.dart';
import 'package:things_clone/providers/database_provider.dart';
import 'package:things_clone/providers/ui_state_providers.dart';

/// Authentic Things 3 subtle read-only system calendar strip shown at the top of Today
/// and inside each day block in Upcoming.
class CalendarDayEventsBox extends ConsumerWidget {
  final DateTime day;
  final bool showPermissionPrompt;

  const CalendarDayEventsBox({
    super.key,
    required this.day,
    this.showPermissionPrompt = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showCalendar = ref.watch(showCalendarEventsProvider);
    if (!showCalendar) return const SizedBox.shrink();

    final snapshot = ref.watch(calendarSnapshotProvider).value;
    if (snapshot == null || !snapshot.supported) {
      return const SizedBox.shrink();
    }

    final palette = ThingsPalette.of(context);

    if (!snapshot.hasPermission) {
      if (!showPermissionPrompt) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () async {
            final granted =
                await ref.read(calendarServiceProvider).requestPermission();
            if (granted) {
              ref.read(calendarRefreshTickProvider.notifier).bump();
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: palette.pillBg.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  CupertinoIcons.calendar,
                  size: 16,
                  color: palette.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '连接系统日历，在「今天」顶部显示只读日程',
                    style: TextStyle(
                      fontSize: 13,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 14,
                  color: palette.textMuted,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final events = snapshot.eventsForDay(day);
    if (events.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: palette.pillBg.withValues(alpha: palette.isDark ? 0.55 : 0.65),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Column(
          children: [
            for (int i = 0; i < events.length; i++) ...[
              _CalendarEventRow(event: events[i], palette: palette),
              if (i < events.length - 1) const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

class _CalendarEventRow extends StatelessWidget {
  final DeviceCalendarEvent event;
  final ThingsPalette palette;

  const _CalendarEventRow({
    required this.event,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final timeLabel =
        event.allDay ? '全天' : ThingsDateUtils.formatTime(event.start);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 3,
          height: 15,
          decoration: BoxDecoration(
            color: event.color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 42,
          child: Text(
            timeLabel,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            event.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              color: palette.textPrimary.withValues(alpha: 0.85),
            ),
          ),
        ),
      ],
    );
  }
}
