import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/core/utils/natural_date_parser.dart';
import 'package:things_clone/data/database/app_database.dart';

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
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTimeOfDay ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null) {
      setState(() {
        _reminderTimeOfDay = picked;
        _reminderCleared = false;
      });
    }
  }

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

            // Reminder time row
            Row(
              children: [
                Icon(
                  CupertinoIcons.bell,
                  size: 19,
                  color: _reminderTimeOfDay != null
                      ? ThingsColors.primaryBlue
                      : palette.textSecondary,
                ),
                const SizedBox(width: 10),
                Text(
                  _reminderTimeOfDay != null
                      ? '提醒时间 ${_reminderTimeOfDay!.format(context)}'
                      : '添加提醒时间',
                  style: TextStyle(
                    fontSize: 14.5,
                    color: _reminderTimeOfDay != null
                        ? ThingsColors.primaryBlue
                        : palette.textPrimary,
                    fontWeight: _reminderTimeOfDay != null
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
                const Spacer(),
                if (_reminderTimeOfDay != null)
                  IconButton(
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
                  child: Text(_reminderTimeOfDay != null ? '修改' : '选择时间'),
                ),
              ],
            ),

            const Divider(height: 12),

            // Mini Calendar (keyed by month so natural-language jumps focus immediately)
            CalendarDatePicker(
              key: ValueKey('${_selectedDate.year}_${_selectedDate.month}_${_selectedDate.day}'),
              initialDate: _selectedDate.isBefore(DateTime(2020))
                  ? today
                  : _selectedDate,
              firstDate: DateTime(2020),
              lastDate: DateTime(2100),
              onDateChanged: (date) {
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
