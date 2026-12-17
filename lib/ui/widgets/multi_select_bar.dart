import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/widgets/move_picker_sheet.dart';
import 'package:things_clone/ui/widgets/tag_picker_sheet.dart';
import 'package:things_clone/ui/widgets/undo_snackbar.dart';
import 'package:things_clone/ui/widgets/when_picker_sheet.dart';

/// Floating Things 3 batch action bar shown at the bottom during multi-select mode.
class MultiSelectActionBar extends ConsumerWidget {
  const MultiSelectActionBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ThingsPalette.of(context);
    final ms = ref.watch(multiSelectProvider);
    final count = ms.selectedIds.length;
    final hasSelection = count > 0;
    final actions = ref.read(todoActionsProvider);

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: palette.cardBg,
          borderRadius: BorderRadius.circular(16),
          boxShadow: palette.expandedCardShadow,
          border: Border.all(
            color: palette.divider.withValues(alpha: 0.8),
            width: 0.7,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _BatchButton(
              icon: CupertinoIcons.calendar,
              label: '何时',
              enabled: hasSelection,
              onTap: () async {
                final res = await showWhenPickerSheet(
                  context,
                  currentSchedule: ScheduleType.anytime,
                );
                if (res == null) return;
                for (final id in ms.selectedIds) {
                  await actions.setTodoSchedule(
                    id,
                    scheduleType: res.scheduleType,
                    startDate: res.startDate,
                    isEvening: res.isEvening,
                    reminderTime: res.reminderTime,
                    clearReminder: res.clearReminder,
                  );
                  if (res.recurrenceRule != null) {
                    await actions.setTodoRecurrence(id, res.recurrenceRule);
                  }
                }
                ref.read(multiSelectProvider.notifier).exit();
              },
            ),
            _BatchButton(
              icon: CupertinoIcons.folder,
              label: '移动',
              enabled: hasSelection,
              onTap: () async {
                final res = await showMovePickerSheet(context);
                if (res == null) return;
                for (final id in ms.selectedIds) {
                  await actions.moveTodo(
                    id,
                    projectId: res.projectId,
                    areaId: res.areaId,
                    headingId: res.headingId,
                    moveToInbox: res.moveToInbox,
                  );
                }
                ref.read(multiSelectProvider.notifier).exit();
              },
            ),
            _BatchButton(
              icon: CupertinoIcons.tag,
              label: '标签',
              enabled: hasSelection,
              onTap: () async {
                final res = await showTagPickerSheet(
                  context,
                  selectedTagIds: const [],
                );
                if (res == null) return;
                for (final id in ms.selectedIds) {
                  await actions.setTodoTags(id, res);
                }
                ref.read(multiSelectProvider.notifier).exit();
              },
            ),
            _BatchButton(
              icon: CupertinoIcons.trash,
              label: '删除',
              color: ThingsColors.deadlineRed,
              enabled: hasSelection,
              onTap: () async {
                HapticFeedback.mediumImpact();
                final deletedIds = ms.selectedIds.toList();
                for (final id in deletedIds) {
                  await actions.softDeleteTodo(id);
                }
                ref.read(multiSelectProvider.notifier).exit();
                if (context.mounted) {
                  showUndoSnackBar(
                    context,
                    message: '已删除 ${deletedIds.length} 条待办',
                    onUndo: () async {
                      for (final id in deletedIds) {
                        await actions.restoreTodo(id);
                      }
                    },
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BatchButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final bool enabled;
  final VoidCallback onTap;

  const _BatchButton({
    required this.icon,
    required this.label,
    this.color,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final activeColor = color ?? ThingsColors.primaryBlue;
    final effectiveColor = enabled ? activeColor : palette.textMuted;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: effectiveColor),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: effectiveColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
