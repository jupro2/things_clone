import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/widgets/inline_todo_card.dart';
import 'package:things_clone/ui/widgets/move_picker_sheet.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';
import 'package:things_clone/ui/widgets/undo_snackbar.dart';
import 'package:things_clone/ui/widgets/when_picker_sheet.dart';

/// Renders either a sleek Things 3 collapsed row (with swipe actions, sibling dimming,
/// and graceful completion animation) or smoothly expands inline into [InlineTodoCard].
class TodoRow extends ConsumerWidget {
  final TodoWithDetails item;
  final bool showContextLabel;
  final bool showScheduleBadge;
  final bool allowInlineExpand;
  final bool showCompletedDate;

  const TodoRow({
    super.key,
    required this.item,
    this.showContextLabel = true,
    this.showScheduleBadge = false,
    this.allowInlineExpand = true,
    this.showCompletedDate = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final multiSelect = ref.watch(multiSelectProvider);
    final expandedId = ref.watch(expandedTodoIdProvider);
    final isExpanded =
        !multiSelect.active && allowInlineExpand && expandedId == item.todo.id;
    final isDimmed = !multiSelect.active &&
        allowInlineExpand &&
        expandedId != null &&
        expandedId != item.todo.id;

    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: isExpanded
          ? InlineTodoCard(item: item)
          : AnimatedOpacity(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              opacity: isDimmed ? 0.48 : 1.0,
              child: _CollapsedTodoRow(
                item: item,
                showContextLabel: showContextLabel,
                showScheduleBadge: showScheduleBadge,
                allowInlineExpand: allowInlineExpand,
                showCompletedDate: showCompletedDate,
              ),
            ),
    );
  }
}

class _CollapsedTodoRow extends ConsumerStatefulWidget {
  final TodoWithDetails item;
  final bool showContextLabel;
  final bool showScheduleBadge;
  final bool allowInlineExpand;
  final bool showCompletedDate;

  const _CollapsedTodoRow({
    required this.item,
    required this.showContextLabel,
    required this.showScheduleBadge,
    required this.allowInlineExpand,
    required this.showCompletedDate,
  });

  @override
  ConsumerState<_CollapsedTodoRow> createState() => _CollapsedTodoRowState();
}

class _CollapsedTodoRowState extends ConsumerState<_CollapsedTodoRow>
    with SingleTickerProviderStateMixin {
  bool _pendingComplete = false;
  Timer? _graceTimer;
  late AnimationController _exitController;
  late Animation<double> _exitSize;
  late Animation<double> _exitFade;

  @override
  void initState() {
    super.initState();
    _exitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 230),
      value: 1.0,
    );
    _exitSize = CurvedAnimation(
      parent: _exitController,
      curve: Curves.easeInOutCubic,
    );
    _exitFade = CurvedAnimation(
      parent: _exitController,
      curve: const Interval(0.3, 1.0, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _graceTimer?.cancel();
    _exitController.dispose();
    super.dispose();
  }

  void _handleCheckboxTap() {
    final todo = widget.item.todo;
    HapticFeedback.selectionClick();

    // Unchecking an already completed/canceled item happens immediately.
    if (!widget.item.isActive) {
      ref.read(todoActionsProvider).toggleTodoComplete(todo);
      return;
    }

    // Tapping again during the grace beat cancels completion cleanly!
    if (_pendingComplete) {
      _graceTimer?.cancel();
      _exitController.value = 1.0;
      setState(() => _pendingComplete = false);
      return;
    }

    setState(() => _pendingComplete = true);
    _graceTimer = Timer(const Duration(milliseconds: 380), () async {
      if (!mounted) return;
      await _exitController.reverse();
      if (!mounted) return;
      await ref.read(todoActionsProvider).toggleTodoComplete(todo);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final multiSelect = ref.watch(multiSelectProvider);
    final isSelected = multiSelect.selectedIds.contains(widget.item.todo.id);
    final item = widget.item;
    final todo = item.todo;
    final hasNotes = todo.notes.trim().isNotEmpty;
    final hasChecklist = item.checklist.isNotEmpty;
    final hasRepeat = item.recurrenceRule != null;
    final visuallyCompleted = item.isCompleted || _pendingComplete;

    Widget content = InkWell(
      onTap: multiSelect.active
          ? () {
              HapticFeedback.selectionClick();
              ref.read(multiSelectProvider.notifier).toggle(todo.id);
            }
          : (widget.allowInlineExpand
              ? () {
                  if (_pendingComplete) return;
                  HapticFeedback.selectionClick();
                  ref.read(expandedTodoIdProvider.notifier).expand(todo.id);
                }
              : null),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        color: isSelected
            ? ThingsColors.primaryBlue.withValues(
                alpha: palette.isDark ? 0.18 : 0.08,
              )
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (multiSelect.active)
              Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  isSelected
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.circle,
                  size: 21,
                  color: isSelected
                      ? ThingsColors.primaryBlue
                      : palette.checkboxBorder,
                ),
              )
            else
              ThingsCheckbox(
                isCompleted: visuallyCompleted,
                isCanceled: item.isCanceled,
                isDashed: item.isSomeday,
                onTap: _handleCheckboxTap,
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (widget.showScheduleBadge &&
                            todo.scheduleType == ScheduleType.scheduled &&
                            todo.startDate != null &&
                            ThingsDateUtils.isTodayOrPast(todo.startDate)) ...[
                          Icon(
                            todo.isEvening
                                ? CupertinoIcons.moon_fill
                                : CupertinoIcons.star_fill,
                            size: 13.5,
                            color: todo.isEvening
                                ? ThingsColors.eveningIndigo
                                : ThingsColors.todayYellow,
                          ),
                          const SizedBox(width: 5),
                        ] else if (widget.showScheduleBadge &&
                            todo.scheduleType == ScheduleType.scheduled &&
                            todo.startDate != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: palette.pillBg,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              ThingsDateUtils.formatShortDate(todo.startDate!),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                        Expanded(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 180),
                            style: TextStyle(
                              fontSize: 15.5,
                              height: 1.28,
                              color: (visuallyCompleted || item.isCanceled)
                                  ? palette.textMuted
                                  : palette.textPrimary,
                              decoration:
                                  (item.isCanceled || _pendingComplete)
                                      ? TextDecoration.lineThrough
                                      : null,
                            ),
                            child: Text(
                              todo.title.isEmpty ? '无标题待办' : todo.title,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if ((widget.showContextLabel && item.contextLabel != null) ||
                        hasNotes ||
                        hasChecklist ||
                        hasRepeat ||
                        item.tags.isNotEmpty ||
                        todo.reminderTime != null) ...[
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 7,
                        runSpacing: 3,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (widget.showContextLabel &&
                              item.contextLabel != null)
                            Text(
                              item.contextLabel!,
                              style: TextStyle(
                                fontSize: 12,
                                color: palette.textSecondary,
                              ),
                            ),
                          if (hasNotes)
                            Icon(
                              CupertinoIcons.doc_text,
                              size: 12.5,
                              color: palette.textMuted,
                            ),
                          if (hasChecklist)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.list_bullet,
                                  size: 12,
                                  color: palette.textMuted,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '${item.completedChecklistCount}/${item.checklist.length}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: palette.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          if (hasRepeat)
                            const Icon(
                              CupertinoIcons.repeat,
                              size: 12,
                              color: ThingsColors.repeatBlue,
                            ),
                          if (todo.reminderTime != null && item.isActive)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.bell_fill,
                                  size: 11.5,
                                  color: palette.textSecondary,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  ThingsDateUtils.formatTime(
                                      todo.reminderTime!),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          for (final tag in item.tags)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: palette.pillBg,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                tag.name,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.showCompletedDate && todo.completedAt != null)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 4),
                child: Text(
                  ThingsDateUtils.formatShortDate(todo.completedAt!),
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.textMuted,
                  ),
                ),
              )
            else if (todo.deadline != null && item.isActive)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.flag_fill,
                      size: 12,
                      color: ThingsDateUtils.isDeadlineUrgent(todo.deadline!)
                          ? ThingsColors.deadlineRed
                          : palette.textMuted,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      ThingsDateUtils.formatDeadlineBadge(todo.deadline!),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight:
                            ThingsDateUtils.isDeadlineUrgent(todo.deadline!)
                                ? FontWeight.w600
                                : FontWeight.w500,
                        color: ThingsDateUtils.isDeadlineUrgent(todo.deadline!)
                            ? ThingsColors.deadlineRed
                            : palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );

    if (widget.allowInlineExpand && !multiSelect.active) {
      content = Slidable(
        key: ValueKey('slide_${todo.id}'),
        startActionPane: ActionPane(
          motion: const DrawerMotion(),
          extentRatio: 0.25,
          children: [
            SlidableAction(
              onPressed: (_) async {
                final res = await showWhenPickerSheet(
                  context,
                  currentSchedule: todo.scheduleType,
                  currentStartDate: todo.startDate,
                  currentIsEvening: todo.isEvening,
                  currentReminderTime: todo.reminderTime,
                );
                if (res != null) {
                  await ref.read(todoActionsProvider).setTodoSchedule(
                        todo.id,
                        scheduleType: res.scheduleType,
                        startDate: res.startDate,
                        isEvening: res.isEvening,
                        reminderTime: res.reminderTime,
                        clearReminder: res.clearReminder,
                      );
                  if (res.recurrenceRule != null) {
                    await ref
                        .read(todoActionsProvider)
                        .setTodoRecurrence(todo.id, res.recurrenceRule);
                  }
                }
              },
              backgroundColor: ThingsColors.todayYellow,
              foregroundColor: Colors.white,
              icon: CupertinoIcons.calendar,
              label: '何时',
            ),
          ],
        ),
        endActionPane: ActionPane(
          motion: const DrawerMotion(),
          extentRatio: 0.44,
          children: [
            SlidableAction(
              onPressed: (_) async {
                final res = await showMovePickerSheet(
                  context,
                  currentProjectId: todo.projectId,
                  currentAreaId: todo.areaId,
                  currentHeadingId: todo.headingId,
                );
                if (res != null) {
                  await ref.read(todoActionsProvider).moveTodo(
                        todo.id,
                        projectId: res.projectId,
                        areaId: res.areaId,
                        headingId: res.headingId,
                        moveToInbox: res.moveToInbox,
                      );
                }
              },
              backgroundColor: ThingsColors.primaryBlue,
              foregroundColor: Colors.white,
              icon: CupertinoIcons.folder,
              label: '移动',
            ),
            SlidableAction(
              onPressed: (_) {
                HapticFeedback.mediumImpact();
                final actions = ref.read(todoActionsProvider);
                final todoId = todo.id;
                actions.softDeleteTodo(todoId);
                showUndoSnackBar(
                  context,
                  message: '已移入废纸篓',
                  onUndo: () => actions.restoreTodo(todoId),
                );
              },
              backgroundColor: ThingsColors.deadlineRed,
              foregroundColor: Colors.white,
              icon: CupertinoIcons.trash,
              label: '删除',
            ),
          ],
        ),
        child: content,
      );
    }

    return SizeTransition(
      sizeFactor: _exitSize,
      alignment: Alignment.topCenter,
      child: FadeTransition(
        opacity: _exitFade,
        child: content,
      ),
    );
  }
}
