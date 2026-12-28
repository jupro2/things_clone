import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/core/utils/natural_date_parser.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/ui/widgets/things_mini_calendar.dart';

class WhenPickerResult {
  final ScheduleType scheduleType;
  final DateTime? startDate;
  final bool isEvening;
  final DateTime? reminderTime;
  final bool clearReminder;
  final RecurrenceRule? recurrenceRule;

  const WhenPickerResult({
    required this.scheduleType,
    this.startDate,
    this.isEvening = false,
    this.reminderTime,
    this.clearReminder = false,
    this.recurrenceRule,
  });
}

Future<WhenPickerResult?> showWhenPickerSheet(
  BuildContext context, {
  required ScheduleType currentSchedule,
  DateTime? currentStartDate,
  bool currentIsEvening = false,
  DateTime? currentReminderTime,
}) {
  return showModalBottomSheet<WhenPickerResult>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _WhenPickerSheet(
      currentSchedule: currentSchedule,
      currentStartDate: currentStartDate,
      currentIsEvening: currentIsEvening,
      currentReminderTime: currentReminderTime,
    ),
  );
}

class _WhenPickerSheet extends StatefulWidget {
  final ScheduleType currentSchedule;
  final DateTime? currentStartDate;
  final bool currentIsEvening;
  final DateTime? currentReminderTime;

  const _WhenPickerSheet({
    required this.currentSchedule,
    this.currentStartDate,
    this.currentIsEvening = false,
    this.currentReminderTime,
  });

  @override
  State<_WhenPickerSheet> createState() => _WhenPickerSheetState();
}

class _WhenPickerSheetState extends State<_WhenPickerSheet> {
  late DateTime _selectedDate;
  TimeOfDay? _reminderTimeOfDay;
  bool _reminderCleared = false;
  final TextEditingController _nlController = TextEditingController();
  NaturalDateMatch? _nlMatch;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.currentStartDate ?? ThingsDateUtils.today();
    if (widget.currentReminderTime != null) {
      _reminderTimeOfDay = TimeOfDay.fromDateTime(widget.currentReminderTime!);
    }
  }

  @override
  void dispose() {
    _nlController.dispose();
    super.dispose();
  }

  void _onNaturalInputChanged(String text) {
    final parsed = NaturalDateParser.parse(text);
    setState(() {
      _nlMatch = parsed;
      if (parsed != null && parsed.startDate != null) {
        _selectedDate = parsed.startDate!;
        if (parsed.reminderTime != null) {
          _reminderTimeOfDay = TimeOfDay.fromDateTime(parsed.reminderTime!);
          _reminderCleared = false;
        }
      }
    });
  }

  void _applyNaturalMatch(NaturalDateMatch match) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(
      WhenPickerResult(
        scheduleType: match.scheduleType,
        startDate: match.startDate,
        isEvening: match.isEvening,
        reminderTime: match.reminderTime,
        clearReminder: match.reminderTime == null,
        recurrenceRule: match.recurrenceRule,
      ),
    );
  }

  DateTime? _combineReminder(DateTime date) {
    if (_reminderTimeOfDay == null) return null;
    return DateTime(
      date.year,
      date.month,
      date.day,
      _reminderTimeOfDay!.hour,
      _reminderTimeOfDay!.minute,
    );
  }

  Future<void> _pickReminderTime() async {
    final initial = _reminderTimeOfDay ?? const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay temp = initial;
    final picked = await showModalBottomSheet<TimeOfDay>(
      context: context,
      builder: (ctx) {
        final palette = ThingsPalette.of(ctx);
        final initDt = DateTime(2026, 1, 1, initial.hour, initial.minute);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(
                        '取消',
                        style: TextStyle(color: palette.textSecondary),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '滚轮设定提醒时间',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(temp),
                      child: const Text(
                        '确定',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                SizedBox(
                  height: 190,
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.time,
                    use24hFormat: true,
                    initialDateTime: initDt,
                    onDateTimeChanged: (dt) {
                      temp = TimeOfDay(hour: dt.hour, minute: dt.minute);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (picked != null) {
      HapticFeedback.selectionClick();
      setState(() {
        _reminderTimeOfDay = picked;
        _reminderCleared = false;
      });
    }
  }

  void _selectQuickTimePreset(TimeOfDay tod) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_reminderTimeOfDay?.hour == tod.hour &&
          _reminderTimeOfDay?.minute == tod.minute) {
        _reminderTimeOfDay = null;
        _reminderCleared = true;
      } else {
        _reminderTimeOfDay = tod;
        _reminderCleared = false;
      }
    });
  }

  String _formatTod24(TimeOfDay tod) =>
      '${tod.hour.toString().padLeft(2, '0')}:${tod.minute.toString().padLeft(2, '0')}';

  void _submitDate(DateTime date, {bool isEvening = false}) {
    Navigator.of(context).pop(
      WhenPickerResult(
        scheduleType: ScheduleType.scheduled,
        startDate: ThingsDateUtils.dateOnly(date),
        isEvening: isEvening,
        reminderTime: _combineReminder(date),
        clearReminder: _reminderCleared || _reminderTimeOfDay == null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final today = ThingsDateUtils.today();
    final tomorrow = ThingsDateUtils.tomorrow();
    final nextWeek = today.add(const Duration(days: 7));

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: palette.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Row(
              children: [
                Text(
                  '何时开始',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const Spacer(),
                if (widget.currentSchedule != ScheduleType.anytime &&
                    widget.currentSchedule != ScheduleType.inbox)
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).pop(
                        const WhenPickerResult(
                          scheduleType: ScheduleType.anytime,
                          clearReminder: true,
                        ),
                      );
                    },
                    child: const Text(
                      '清除时间',
                      style: TextStyle(color: ThingsColors.deadlineRed),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Authentic Things 3 natural-language date/time input bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: palette.searchBg,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.sparkles,
                    size: 16,
                    color: _nlMatch != null
                        ? ThingsColors.primaryBlue
                        : palette.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _nlController,
                      onChanged: _onNaturalInputChanged,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        if (_nlMatch != null) _applyNaturalMatch(_nlMatch!);
                      },
                      style: TextStyle(
                        fontSize: 14.5,
                        color: palette.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: '输入时间或重复，如：明天8点、每周五、3天后...',
                        hintStyle: TextStyle(
                          fontSize: 13.5,
                          color: palette.textMuted,
                        ),
                        isCollapsed: true,
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  if (_nlController.text.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _nlController.clear();
                        _onNaturalInputChanged('');
                      },
                      child: Icon(
                        CupertinoIcons.clear_circled_solid,
                        size: 16,
                        color: palette.textMuted,
                      ),
                    ),
                ],
              ),
            ),

            if (_nlMatch != null) ...[
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _applyNaturalMatch(_nlMatch!),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: ThingsColors.primaryBlue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: ThingsColors.primaryBlue.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        CupertinoIcons.calendar_badge_plus,
                        size: 18,
                        color: ThingsColors.primaryBlue,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '识别为：${_nlMatch!.describe()}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: ThingsColors.primaryBlue,
                          ),
                        ),
                      ),
                      const Text(
                        '点此选定',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: ThingsColors.primaryBlue,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),

            // Authentic Things 3 quick shortcuts
            _QuickWhenTile(
              icon: CupertinoIcons.star_fill,
              iconColor: ThingsColors.todayYellow,
              title: '今天',
              trailing: ThingsDateUtils.weekdayShortZh(today.weekday),
              onTap: () => _submitDate(today),
            ),
            _QuickWhenTile(
              icon: CupertinoIcons.moon_fill,
              iconColor: ThingsColors.eveningIndigo,
              title: '今晚',
              trailing: '今天晚间',
              onTap: () => _submitDate(today, isEvening: true),
            ),
            _QuickWhenTile(
              icon: CupertinoIcons.sunrise_fill,
              iconColor: Colors.orangeAccent,
              title: '明天',
              trailing: ThingsDateUtils.weekdayShortZh(tomorrow.weekday),
              onTap: () => _submitDate(tomorrow),
            ),
            _QuickWhenTile(
              icon: CupertinoIcons.calendar,
              iconColor: ThingsColors.upcomingRed,
              title: '下周',
              trailing: ThingsDateUtils.formatShortDate(nextWeek),
              onTap: () => _submitDate(nextWeek),
            ),
            _QuickWhenTile(
              icon: CupertinoIcons.archivebox_fill,
              iconColor: ThingsColors.somedayTan,
              title: '某天',
              trailing: '暂不排期',
              onTap: () {
                Navigator.of(context).pop(
                  const WhenPickerResult(
                    scheduleType: ScheduleType.someday,
                    clearReminder: true,
                  ),
                );
              },
            ),

            const Divider(height: 20),

            // Reminder time row + 1-tap quick preset pills
            Row(
              children: [
                Icon(
                  _reminderTimeOfDay != null
                      ? CupertinoIcons.bell_fill
                      : CupertinoIcons.bell,
                  size: 19,
                  color: _reminderTimeOfDay != null
                      ? ThingsColors.primaryBlue
                      : palette.textSecondary,
                ),
                const SizedBox(width: 10),
                Text(
                  _reminderTimeOfDay != null
                      ? '提醒时间 ${_formatTod24(_reminderTimeOfDay!)}'
                      : '添加准点提醒',
                  style: TextStyle(
                    fontSize: 14.5,
                    color: _reminderTimeOfDay != null
                        ? ThingsColors.primaryBlue
                        : palette.textPrimary,
                    fontWeight: _reminderTimeOfDay != null
                        ? FontWeight.w600
                        : FontWeight.w500,
                  ),
                ),
                const Spacer(),
                if (_reminderTimeOfDay != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close, size: 18, color: palette.textMuted),
                    onPressed: () {
                      setState(() {
                        _reminderTimeOfDay = null;
                        _reminderCleared = true;
                      });
                    },
                  ),
                TextButton(
                  onPressed: _pickReminderTime,
                  child: Text(_reminderTimeOfDay != null ? '滚轮修改' : '自定义滚轮'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final preset in const <TimeOfDay>[
                    TimeOfDay(hour: 9, minute: 0),
                    TimeOfDay(hour: 12, minute: 0),
                    TimeOfDay(hour: 15, minute: 0),
                    TimeOfDay(hour: 18, minute: 0),
                    TimeOfDay(hour: 20, minute: 30),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: _QuickTimePill(
                        label: _formatTod24(preset),
                        selected: _reminderTimeOfDay?.hour == preset.hour &&
                            _reminderTimeOfDay?.minute == preset.minute,
                        onTap: () => _selectQuickTimePreset(preset),
                      ),
                    ),
                  _QuickTimePill(
                    label: '+1小时',
                    selected: false,
                    onTap: () {
                      final plusOne =
                          DateTime.now().add(const Duration(hours: 1));
                      HapticFeedback.selectionClick();
                      setState(() {
                        _selectedDate = ThingsDateUtils.dateOnly(plusOne);
                        _reminderTimeOfDay =
                            TimeOfDay(hour: plusOne.hour, minute: plusOne.minute);
                        _reminderCleared = false;
                      });
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),

            const Divider(height: 12),

            // Authentic Things 3 minimalist flat mini calendar
            ThingsMiniCalendar(
              selectedDate: _selectedDate.isBefore(DateTime(2020))
                  ? today
                  : _selectedDate,
              onDateSelected: (date) {
                setState(() => _selectedDate = date);
              },
            ),

            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: ThingsColors.primaryBlue,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _submitDate(_selectedDate),
                child: Text(
                  '安排在 ${ThingsDateUtils.formatShortDate(_selectedDate)}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickTimePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _QuickTimePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? ThingsColors.primaryBlue : palette.pillBg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : palette.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _QuickWhenTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String trailing;
  final VoidCallback onTap;

  const _QuickWhenTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 20),
            const SizedBox(width: 12),
            Text(
              title,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w500,
                color: palette.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              trailing,
              style: TextStyle(
                fontSize: 13,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
