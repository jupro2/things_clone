import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';

class RepeatPickerResult {
  final RecurrenceRule? rule;
  const RepeatPickerResult({this.rule});
}

Future<RepeatPickerResult?> showRepeatPickerSheet(
  BuildContext context, {
  RecurrenceRule? currentRule,
}) {
  return showModalBottomSheet<RepeatPickerResult>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _RepeatPickerSheet(currentRule: currentRule),
  );
}

class _RepeatPickerSheet extends StatefulWidget {
  final RecurrenceRule? currentRule;

  const _RepeatPickerSheet({this.currentRule});

  @override
  State<_RepeatPickerSheet> createState() => _RepeatPickerSheetState();
}

class _RepeatPickerSheetState extends State<_RepeatPickerSheet> {
  late RecurrenceMode _mode;
  late RecurrenceFrequency _frequency;
  late int _interval;
  late Set<int> _weekdays;

  @override
  void initState() {
    super.initState();
    final r = widget.currentRule;
    _mode = r?.mode ?? RecurrenceMode.regularly;
    _frequency = r?.frequency ?? RecurrenceFrequency.daily;
    _interval = r?.interval ?? 1;
    _weekdays = {...(r?.weekdays ?? const [])};
  }

  RecurrenceRule _buildRule() {
    return RecurrenceRule(
      mode: _mode,
      frequency: _frequency,
      interval: _interval,
      weekdays: (_mode == RecurrenceMode.regularly &&
              _frequency == RecurrenceFrequency.weekly)
          ? (_weekdays.toList()..sort())
          : const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final previewRule = _buildRule();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: palette.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                const Icon(
                  CupertinoIcons.repeat,
                  color: ThingsColors.repeatBlue,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  '重复规则',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const Spacer(),
                if (widget.currentRule != null)
                  TextButton(
                    onPressed: () => Navigator.of(context)
                        .pop(const RepeatPickerResult(rule: null)),
                    child: const Text(
                      '停止重复',
                      style: TextStyle(color: ThingsColors.deadlineRed),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),

            // Mode selector (iOS-style sliding segmented control)
            SizedBox(
              width: double.infinity,
              child: CupertinoSlidingSegmentedControl<RecurrenceMode>(
                backgroundColor: palette.pillBg,
                thumbColor: palette.cardBg,
                groupValue: _mode,
                children: const {
                  RecurrenceMode.regularly: Padding(
                    padding: EdgeInsets.symmetric(vertical: 7),
                    child: Text(
                      '按计划定期',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  RecurrenceMode.afterCompletion: Padding(
                    padding: EdgeInsets.symmetric(vertical: 7),
                    child: Text(
                      '完成后间隔',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                },
                onValueChanged: (v) {
                  if (v != null) setState(() => _mode = v);
                },
              ),
            ),
            const SizedBox(height: 16),

            // Interval & Frequency
            Row(
              children: [
                Text(
                  '频率：每',
                  style: TextStyle(fontSize: 15, color: palette.textPrimary),
                ),
                const SizedBox(width: 10),
                Container(
                  decoration: BoxDecoration(
                    color: palette.pillBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.remove, size: 18),
                        onPressed: _interval > 1
                            ? () => setState(() => _interval--)
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '$_interval',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.add, size: 18),
                        onPressed: () => setState(() => _interval++),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<RecurrenceFrequency>(
                    initialValue: _frequency,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      filled: true,
                      fillColor: palette.pillBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: RecurrenceFrequency.daily,
                        child: Text('天'),
                      ),
                      DropdownMenuItem(
                        value: RecurrenceFrequency.weekly,
                        child: Text('周'),
                      ),
                      DropdownMenuItem(
                        value: RecurrenceFrequency.monthly,
                        child: Text('月'),
                      ),
                      DropdownMenuItem(
                        value: RecurrenceFrequency.yearly,
                        child: Text('年'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _frequency = v);
                    },
                  ),
                ),
              ],
            ),

            // Weekday pills when Weekly + Regularly
            if (_mode == RecurrenceMode.regularly &&
                _frequency == RecurrenceFrequency.weekly) ...[
              const SizedBox(height: 16),
              Text(
                '指定星期（可选）',
                style: TextStyle(
                  fontSize: 13,
                  color: palette.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(7, (idx) {
                  final wd = idx + 1;
                  final selected = _weekdays.contains(wd);
                  return FilterChip(
                    label: Text(ThingsDateUtils.weekdayShortZh(wd)),
                    selected: selected,
                    onSelected: (val) {
                      setState(() {
                        if (val) {
                          _weekdays.add(wd);
                        } else {
                          _weekdays.remove(wd);
                        }
                      });
                    },
                  );
                }),
              ),
            ],

            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: palette.pillBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '预览：${previewRule.describe()}',
                style: TextStyle(
                  fontSize: 13.5,
                  color: palette.textSecondary,
                ),
              ),
            ),

            const SizedBox(height: 16),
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
                onPressed: () => Navigator.of(context).pop(
                  RepeatPickerResult(rule: previewRule),
                ),
                child: const Text(
                  '保存重复规则',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
