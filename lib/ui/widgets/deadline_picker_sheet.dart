import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/core/utils/natural_date_parser.dart';
import 'package:things_clone/ui/widgets/things_mini_calendar.dart';

/// Result wrapper so null return means dismissed, while `deadline: null` clears the deadline.
class DeadlinePickerResult {
  final DateTime? deadline;
  const DeadlinePickerResult({this.deadline});
}

Future<DeadlinePickerResult?> showDeadlinePickerSheet(
  BuildContext context, {
  DateTime? currentDeadline,
}) {
  return showModalBottomSheet<DeadlinePickerResult>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _DeadlinePickerSheet(currentDeadline: currentDeadline),
  );
}

class _DeadlinePickerSheet extends StatefulWidget {
  final DateTime? currentDeadline;

  const _DeadlinePickerSheet({this.currentDeadline});

  @override
  State<_DeadlinePickerSheet> createState() => _DeadlinePickerSheetState();
}

class _DeadlinePickerSheetState extends State<_DeadlinePickerSheet> {
  late DateTime _selected;
  final TextEditingController _nlController = TextEditingController();
  NaturalDateMatch? _nlMatch;

  @override
  void initState() {
    super.initState();
    _selected = widget.currentDeadline ?? ThingsDateUtils.today();
  }

  @override
  void dispose() {
    _nlController.dispose();
    super.dispose();
  }

  void _onNaturalChanged(String text) {
    final parsed = NaturalDateParser.parse(text, allowRecurrence: false);
    final valid = parsed?.startDate != null ? parsed : null;
    setState(() {
      _nlMatch = valid;
      if (valid?.startDate != null) {
        _selected = valid!.startDate!;
      }
    });
  }

  void _submit(DateTime date) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(
      DeadlinePickerResult(deadline: ThingsDateUtils.dateOnly(date)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final today = ThingsDateUtils.today();

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          10,
          16,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
                const Icon(
                  CupertinoIcons.flag_fill,
                  color: ThingsColors.deadlineRed,
                  size: 19,
                ),
                const SizedBox(width: 8),
                Text(
                  '截止日期',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const Spacer(),
                if (widget.currentDeadline != null)
                  TextButton(
                    onPressed: () => Navigator.of(context)
                        .pop(const DeadlinePickerResult(deadline: null)),
                    child: const Text(
                      '清除截止日期',
                      style: TextStyle(color: ThingsColors.deadlineRed),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Natural language deadline input bar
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
                        ? ThingsColors.deadlineRed
                        : palette.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _nlController,
                      onChanged: _onNaturalChanged,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        if (_nlMatch?.startDate != null) {
                          _submit(_nlMatch!.startDate!);
                        }
                      },
                      style: TextStyle(
                        fontSize: 14.5,
                        color: palette.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: '输入截止日期，如：周五、3天后、月底、12月25日...',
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
                        _onNaturalChanged('');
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

            if (_nlMatch?.startDate != null) ...[
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _submit(_nlMatch!.startDate!),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: ThingsColors.deadlineRed.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: ThingsColors.deadlineRed.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        CupertinoIcons.flag_fill,
                        size: 16,
                        color: ThingsColors.deadlineRed,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '识别为：${ThingsDateUtils.formatShortDate(_nlMatch!.startDate!)} ${ThingsDateUtils.weekdayShortZh(_nlMatch!.startDate!.weekday)} 截止',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: ThingsColors.deadlineRed,
                          ),
                        ),
                      ),
                      const Text(
                        '点此选定',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: ThingsColors.deadlineRed,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 10),
            Row(
              children: [
                _QuickPresetPill(label: '今天', onTap: () => _submit(today)),
                const SizedBox(width: 6),
                _QuickPresetPill(
                  label: '明天',
                  onTap: () => _submit(today.add(const Duration(days: 1))),
                ),
                const SizedBox(width: 6),
                _QuickPresetPill(
                  label: '3天后',
                  onTap: () => _submit(today.add(const Duration(days: 3))),
                ),
                const SizedBox(width: 6),
                _QuickPresetPill(
                  label: '本月底',
                  onTap: () =>
                      _submit(DateTime(today.year, today.month + 1, 0)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ThingsMiniCalendar(
              selectedDate: _selected,
              accentColor: ThingsColors.deadlineRed,
              onDateSelected: (d) => setState(() => _selected = d),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: ThingsColors.deadlineRed,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _submit(_selected),
                child: Text(
                  '设为 ${ThingsDateUtils.formatShortDate(_selected)} 截止',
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

class _QuickPresetPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickPresetPill({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: palette.pillBg,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
