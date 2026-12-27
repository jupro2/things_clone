import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';

/// Authentic Things 3 minimalist flat mini calendar.
/// Replaces the bulky Material CalendarDatePicker with Monday-first compact rows,
/// tabular Inter numerals, subtle today highlight, and smooth month transitions.
class ThingsMiniCalendar extends StatefulWidget {
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;
  final Color accentColor;

  const ThingsMiniCalendar({
    super.key,
    required this.selectedDate,
    required this.onDateSelected,
    this.accentColor = ThingsColors.primaryBlue,
  });

  @override
  State<ThingsMiniCalendar> createState() => _ThingsMiniCalendarState();
}

class _ThingsMiniCalendarState extends State<ThingsMiniCalendar> {
  late DateTime _displayMonth;

  @override
  void initState() {
    super.initState();
    _displayMonth = DateTime(widget.selectedDate.year, widget.selectedDate.month);
  }

  @override
  void didUpdateWidget(covariant ThingsMiniCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDate.year != widget.selectedDate.year ||
        oldWidget.selectedDate.month != widget.selectedDate.month) {
      _displayMonth =
          DateTime(widget.selectedDate.year, widget.selectedDate.month);
    }
  }

  void _shiftMonth(int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      _displayMonth = DateTime(_displayMonth.year, _displayMonth.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final today = ThingsDateUtils.today();
    final year = _displayMonth.year;
    final month = _displayMonth.month;
    final firstDay = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    // Monday = 0 .. Sunday = 6
    final leadingBlanks = (firstDay.weekday - DateTime.monday) % 7;
    final totalCells = leadingBlanks + daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Month header row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              Text(
                '$year年$month月',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              _MonthNavButton(
                icon: CupertinoIcons.chevron_left,
                onTap: () => _shiftMonth(-1),
              ),
              const SizedBox(width: 4),
              _MonthNavButton(
                icon: CupertinoIcons.chevron_right,
                onTap: () => _shiftMonth(1),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),

        // Weekday labels
        Row(
          children: weekdays
              .map(
                (label) => Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 6),

        // Compact date grid
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: Column(
            key: ValueKey('${year}_$month'),
            children: List.generate(rowCount, (row) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: List.generate(7, (col) {
                    final cellIdx = row * 7 + col;
                    final dayNum = cellIdx - leadingBlanks + 1;
                    if (dayNum < 1 || dayNum > daysInMonth) {
                      return const Expanded(child: SizedBox(height: 36));
                    }
                    final date = DateTime(year, month, dayNum);
                    final isSelected =
                        ThingsDateUtils.isSameDay(date, widget.selectedDate);
                    final isToday = ThingsDateUtils.isSameDay(date, today);
                    final isPast = date.isBefore(today);

                    return Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onDateSelected(date);
                        },
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            curve: Curves.easeOutCubic,
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? widget.accentColor
                                  : (isToday
                                      ? widget.accentColor
                                          .withValues(alpha: 0.12)
                                      : Colors.transparent),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '$dayNum',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: (isSelected || isToday)
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: isSelected
                                    ? Colors.white
                                    : (isToday
                                        ? widget.accentColor
                                        : (isPast
                                            ? palette.textMuted
                                            : palette.textPrimary)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _MonthNavButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _MonthNavButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: palette.pillBg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 15, color: palette.textSecondary),
      ),
    );
  }
}
