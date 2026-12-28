import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/core/utils/natural_date_parser.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/widgets/deadline_picker_sheet.dart';
import 'package:things_clone/ui/widgets/move_picker_sheet.dart';
import 'package:things_clone/ui/widgets/repeat_picker_sheet.dart';
import 'package:things_clone/ui/widgets/smart_notes_view.dart';
import 'package:things_clone/ui/widgets/tag_picker_sheet.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';
import 'package:things_clone/ui/widgets/undo_snackbar.dart';
import 'package:things_clone/ui/widgets/when_picker_sheet.dart';

/// Signature Things 3 inline elevated white editing card.
/// Expands in place inside any list with soft shadow, checklist editor, tags, and bottom action bar.
class InlineTodoCard extends ConsumerStatefulWidget {
  final TodoWithDetails item;
  final bool autofocusTitle;

  const InlineTodoCard({
    super.key,
    required this.item,
    this.autofocusTitle = false,
  });

  @override
  ConsumerState<InlineTodoCard> createState() => _InlineTodoCardState();
}

class _InlineTodoCardState extends ConsumerState<InlineTodoCard>
    with SingleTickerProviderStateMixin {
  late TextEditingController _titleController;
  late TextEditingController _notesController;
  final TextEditingController _newChecklistController = TextEditingController();
  final FocusNode _titleFocus = FocusNode();
  final FocusNode _notesFocus = FocusNode();
  final FocusNode _checklistFocus = FocusNode();
  bool _editingNotes = false;
  bool _showChecklistInput = false;
  Timer? _debounce;
  NaturalDateMatch? _titleDateSuggestion;
  String? _dismissedDatePhrase;
  late AnimationController _entryController;
  late Animation<double> _scaleAnim;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.item.todo.title);
    _notesController = TextEditingController(text: widget.item.todo.notes);
    _editingNotes = widget.item.todo.notes.trim().isEmpty;
    _notesFocus.addListener(() {
      if (!_notesFocus.hasFocus && mounted) {
        setState(() {
          _editingNotes = _notesController.text.trim().isEmpty;
        });
      }
    });

    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _scaleAnim = Tween<double>(begin: 0.975, end: 1.0).animate(
      CurvedAnimation(parent: _entryController, curve: Curves.easeOutBack),
    );
    _fadeAnim = CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOutCubic,
    );
    _entryController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.autofocusTitle || widget.item.todo.title.isEmpty) {
        _titleFocus.requestFocus();
      }
      // Smoothly bring the expanded card into view (above soft keyboard on Android)
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  void didUpdateWidget(covariant InlineTodoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.todo.id != widget.item.todo.id) {
      _titleController.text = widget.item.todo.title;
      _notesController.text = widget.item.todo.notes;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _flushTextImmediately();
    _entryController.dispose();
    _titleController.dispose();
    _notesController.dispose();
    _newChecklistController.dispose();
    _titleFocus.dispose();
    _notesFocus.dispose();
    _checklistFocus.dispose();
    super.dispose();
  }

  void _scheduleTextSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), _flushTextImmediately);
    _refreshTitleDateSuggestion();
  }

  void _refreshTitleDateSuggestion() {
    final parsed = NaturalDateParser.parse(_titleController.text);
    final next = (parsed != null && parsed.matchedText != _dismissedDatePhrase)
        ? parsed
        : null;
    if (next?.matchedText != _titleDateSuggestion?.matchedText ||
        next?.describe() != _titleDateSuggestion?.describe()) {
      setState(() => _titleDateSuggestion = next);
    }
  }

  Future<void> _applyTitleDateSuggestion() async {
    final match = _titleDateSuggestion;
    if (match == null) return;
    HapticFeedback.selectionClick();

    final cleaned = match.stripFrom(_titleController.text);
    final updatedTitle = cleaned.isNotEmpty ? cleaned : _titleController.text;
    _titleController.text = updatedTitle;
    _titleController.selection =
        TextSelection.collapsed(offset: updatedTitle.length);
    setState(() => _titleDateSuggestion = null);

    await ref.read(todoActionsProvider).updateTodoText(
          widget.item.todo.id,
          title: updatedTitle,
        );
    await ref.read(todoActionsProvider).setTodoSchedule(
          widget.item.todo.id,
          scheduleType: match.scheduleType,
          startDate: match.startDate,
          isEvening: match.isEvening,
          reminderTime: match.reminderTime,
          clearReminder: match.reminderTime == null,
        );
    if (match.recurrenceRule != null) {
      await ref
          .read(todoActionsProvider)
          .setTodoRecurrence(widget.item.todo.id, match.recurrenceRule);
    }
  }

  void _flushTextImmediately() {
    final newTitle = _titleController.text;
    final newNotes = _notesController.text;
    if (newTitle != widget.item.todo.title ||
        newNotes != widget.item.todo.notes) {
      ref.read(todoActionsProvider).updateTodoText(
            widget.item.todo.id,
            title: newTitle,
            notes: newNotes,
          );
    }
  }

  Future<void> _addChecklistItem() async {
    final text = _newChecklistController.text.trim();
    if (text.isEmpty) return;
    await ref
        .read(todoActionsProvider)
        .addChecklistItem(widget.item.todo.id, text);
    _newChecklistController.clear();
    _checklistFocus.requestFocus();
  }

  Future<void> _openWhenPicker() async {
    final res = await showWhenPickerSheet(
      context,
      currentSchedule: widget.item.todo.scheduleType,
      currentStartDate: widget.item.todo.startDate,
      currentIsEvening: widget.item.todo.isEvening,
      currentReminderTime: widget.item.todo.reminderTime,
    );
    if (res != null) {
      await ref.read(todoActionsProvider).setTodoSchedule(
            widget.item.todo.id,
            scheduleType: res.scheduleType,
            startDate: res.startDate,
            isEvening: res.isEvening,
            reminderTime: res.reminderTime,
            clearReminder: res.clearReminder,
          );
      if (res.recurrenceRule != null) {
        await ref
            .read(todoActionsProvider)
            .setTodoRecurrence(widget.item.todo.id, res.recurrenceRule);
      }
    }
  }

  Future<void> _openDeadlinePicker() async {
    final res = await showDeadlinePickerSheet(
      context,
      currentDeadline: widget.item.todo.deadline,
    );
    if (res != null) {
      await ref
          .read(todoActionsProvider)
          .setTodoDeadline(widget.item.todo.id, res.deadline);
    }
  }

  Future<void> _openRepeatPicker() async {
    final res = await showRepeatPickerSheet(
      context,
      currentRule: widget.item.recurrenceRule,
    );
    if (res != null) {
      await ref
          .read(todoActionsProvider)
          .setTodoRecurrence(widget.item.todo.id, res.rule);
    }
  }

  Future<void> _openTagPicker() async {
    final res = await showTagPickerSheet(
      context,
      selectedTagIds: widget.item.tags.map((t) => t.id).toList(),
    );
    if (res != null) {
      await ref.read(todoActionsProvider).setTodoTags(widget.item.todo.id, res);
    }
  }

  Future<void> _openMovePicker() async {
    final res = await showMovePickerSheet(
      context,
      currentProjectId: widget.item.todo.projectId,
      currentAreaId: widget.item.todo.areaId,
      currentHeadingId: widget.item.todo.headingId,
    );
    if (res != null) {
      await ref.read(todoActionsProvider).moveTodo(
            widget.item.todo.id,
            projectId: res.projectId,
            areaId: res.areaId,
            headingId: res.headingId,
            moveToInbox: res.moveToInbox,
          );
    }
  }

  void _collapse() {
    _flushTextImmediately();
    // Auto-delete empty newly-created todo if user didn't type anything
    if (_titleController.text.trim().isEmpty &&
        _notesController.text.trim().isEmpty &&
        widget.item.checklist.isEmpty) {
      ref.read(todoActionsProvider).permanentlyDeleteTodo(widget.item.todo.id);
    }
    ref.read(expandedTodoIdProvider.notifier).collapse();
  }

  Widget _buildWhenChip(ThingsPalette palette) {
    final todo = widget.item.todo;
    if (todo.scheduleType == ScheduleType.scheduled && todo.startDate != null) {
      final isToday = ThingsDateUtils.isTodayOrPast(todo.startDate);
      final icon = todo.isEvening
          ? CupertinoIcons.moon_fill
          : (isToday ? CupertinoIcons.star_fill : CupertinoIcons.calendar);
      final color = todo.isEvening
          ? ThingsColors.eveningIndigo
          : (isToday ? ThingsColors.todayYellow : ThingsColors.upcomingRed);
      final label = todo.isEvening
          ? '今晚'
          : ThingsDateUtils.formatShortDate(todo.startDate!);
      final reminderSuffix = todo.reminderTime != null
          ? ' · ${ThingsDateUtils.formatTime(todo.reminderTime!)}'
          : '';
      return _MetaChip(
        icon: icon,
        iconColor: color,
        label: '$label$reminderSuffix',
        onTap: _openWhenPicker,
      );
    }
    if (todo.scheduleType == ScheduleType.someday) {
      return _MetaChip(
        icon: CupertinoIcons.archivebox_fill,
        iconColor: ThingsColors.somedayTan,
        label: '某天',
        onTap: _openWhenPicker,
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final item = widget.item;
    final todo = item.todo;
    final rule = item.recurrenceRule;

    return FadeTransition(
      opacity: _fadeAnim,
      child: ScaleTransition(
        scale: _scaleAnim,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: palette.cardBg,
            borderRadius: BorderRadius.circular(14),
            boxShadow: palette.expandedCardShadow,
            border: Border.all(
              color: palette.divider.withValues(alpha: 0.7),
              width: 0.7,
            ),
          ),
          child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Checkbox + Editable Title + Done button
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: ThingsCheckbox(
                    isCompleted: item.isCompleted,
                    isCanceled: item.isCanceled,
                    isDashed: item.isSomeday,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ref.read(todoActionsProvider).toggleTodoComplete(todo);
                      ref.read(expandedTodoIdProvider.notifier).collapse();
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _titleController,
                    focusNode: _titleFocus,
                    maxLines: null,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _collapse(),
                    onChanged: (_) => _scheduleTextSave(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: palette.textPrimary,
                      height: 1.3,
                    ),
                    decoration: InputDecoration(
                      hintText: '新待办事项',
                      hintStyle: TextStyle(color: palette.textMuted),
                      isCollapsed: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '收起',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: Icon(
                    Icons.keyboard_arrow_up_rounded,
                    color: palette.textSecondary,
                  ),
                  onPressed: _collapse,
                ),
              ],
            ),

            // Smart natural-language date/time suggestion detected from title
            if (_titleDateSuggestion != null)
              Padding(
                padding: const EdgeInsets.only(left: 34, top: 4, bottom: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: _applyTitleDateSuggestion,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color:
                              ThingsColors.primaryBlue.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: ThingsColors.primaryBlue
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              CupertinoIcons.sparkles,
                              size: 13,
                              color: ThingsColors.primaryBlue,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '设为 ${_titleDateSuggestion!.describe()}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: ThingsColors.primaryBlue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _dismissedDatePhrase =
                              _titleDateSuggestion?.matchedText;
                          _titleDateSuggestion = null;
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: palette.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Row 2: Notes Field (clickable links & lightweight Markdown when unfocused)
            Padding(
              padding: const EdgeInsets.only(left: 34, right: 8, top: 2),
              child: (!_editingNotes && _notesController.text.trim().isNotEmpty)
                  ? SmartNotesView(
                      text: _notesController.text,
                      baseStyle: TextStyle(
                        fontSize: 14,
                        color: palette.textSecondary,
                        height: 1.45,
                      ),
                      onTapToEdit: () {
                        setState(() => _editingNotes = true);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _notesFocus.requestFocus();
                        });
                      },
                    )
                  : TextField(
                      controller: _notesController,
                      focusNode: _notesFocus,
                      maxLines: null,
                      onChanged: (_) => _scheduleTextSave(),
                      style: TextStyle(
                        fontSize: 14,
                        color: palette.textSecondary,
                        height: 1.45,
                      ),
                      decoration: InputDecoration(
                        hintText: '备注',
                        hintStyle: TextStyle(
                          color: palette.textMuted,
                          fontSize: 14,
                        ),
                        isCollapsed: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        border: InputBorder.none,
                      ),
                    ),
            ),

            // Row 3: Checklist Items
            if (item.checklist.isNotEmpty || _showChecklistInput) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 34, right: 4),
                child: Column(
                  children: [
                    for (final c in item.checklist)
                      _EditableChecklistRow(
                        key: ValueKey('chk_${c.id}'),
                        item: c,
                        onToggle: () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(todoActionsProvider)
                              .toggleChecklistItem(c);
                        },
                        onChangedTitle: (newTitle) {
                          ref
                              .read(todoActionsProvider)
                              .updateChecklistItemTitle(
                                c.id,
                                newTitle,
                                todoId: c.todoId,
                              );
                        },
                        onDelete: () => ref
                            .read(todoActionsProvider)
                            .deleteChecklistItem(c.id, todoId: c.todoId),
                        onSubmittedNext: () {
                          setState(() => _showChecklistInput = true);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) _checklistFocus.requestFocus();
                          });
                        },
                      ),
                    if (_showChecklistInput)
                      Row(
                        children: [
                          Icon(
                            CupertinoIcons.circle,
                            size: 17,
                            color: palette.checkboxBorder,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _newChecklistController,
                              focusNode: _checklistFocus,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _addChecklistItem(),
                              style: TextStyle(
                                fontSize: 14,
                                color: palette.textPrimary,
                              ),
                              decoration: InputDecoration(
                                hintText: '输入子清单条目并回车...',
                                hintStyle: TextStyle(
                                  fontSize: 13.5,
                                  color: palette.textMuted,
                                ),
                                isCollapsed: true,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.add_circle_outline,
                              size: 18,
                              color: ThingsColors.primaryBlue,
                            ),
                            onPressed: _addChecklistItem,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],

            // Row 4: Metadata Chips (When, Deadline, Repeat, Project/Area, Tags)
            if (todo.scheduleType == ScheduleType.scheduled ||
                todo.scheduleType == ScheduleType.someday ||
                todo.deadline != null ||
                rule != null ||
                item.tags.isNotEmpty ||
                item.contextLabel != null) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(left: 34),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildWhenChip(palette),
                    if (todo.deadline != null)
                      _MetaChip(
                        icon: CupertinoIcons.flag_fill,
                        iconColor: ThingsDateUtils.isDeadlineUrgent(
                                todo.deadline!)
                            ? ThingsColors.deadlineRed
                            : palette.textSecondary,
                        label: ThingsDateUtils.formatDeadlineBadge(
                            todo.deadline!),
                        textColor: ThingsDateUtils.isDeadlineUrgent(
                                todo.deadline!)
                            ? ThingsColors.deadlineRed
                            : null,
                        onTap: _openDeadlinePicker,
                      ),
                    if (rule != null)
                      _MetaChip(
                        icon: CupertinoIcons.repeat,
                        iconColor: ThingsColors.repeatBlue,
                        label: rule.describe(),
                        onTap: _openRepeatPicker,
                      ),
                    if (item.contextLabel != null)
                      _MetaChip(
                        icon: item.project != null
                            ? CupertinoIcons.circle
                            : CupertinoIcons.cube,
                        iconColor: item.project != null
                            ? ThingsColors.projectBlue
                            : ThingsColors.areaGray,
                        label: item.heading != null
                            ? '${item.contextLabel!} › ${item.heading!.title}'
                            : item.contextLabel!,
                        onTap: _openMovePicker,
                      ),
                    for (final tag in item.tags)
                      _MetaChip(
                        icon: CupertinoIcons.tag_fill,
                        iconColor: palette.textSecondary,
                        label: tag.name,
                        onTap: _openTagPicker,
                      ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 10),
            Divider(height: 1, color: palette.divider),
            const SizedBox(height: 4),

            // Row 5: Bottom Action Toolbar (authentic Things 3 icon row)
            Row(
              children: [
                _ToolbarIconButton(
                  icon: CupertinoIcons.calendar,
                  tooltip: '何时',
                  active: todo.scheduleType == ScheduleType.scheduled ||
                      todo.scheduleType == ScheduleType.someday,
                  onTap: _openWhenPicker,
                ),
                _ToolbarIconButton(
                  icon: CupertinoIcons.tag,
                  tooltip: '标签',
                  active: item.tags.isNotEmpty,
                  onTap: _openTagPicker,
                ),
                _ToolbarIconButton(
                  icon: CupertinoIcons.list_bullet,
                  tooltip: '子清单',
                  active: item.checklist.isNotEmpty || _showChecklistInput,
                  onTap: () {
                    setState(() => _showChecklistInput = true);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _checklistFocus.requestFocus();
                    });
                  },
                ),
                _ToolbarIconButton(
                  icon: CupertinoIcons.flag,
                  tooltip: '截止日期',
                  active: todo.deadline != null,
                  activeColor: ThingsColors.deadlineRed,
                  onTap: _openDeadlinePicker,
                ),
                _ToolbarIconButton(
                  icon: CupertinoIcons.repeat,
                  tooltip: '重复',
                  active: rule != null,
                  onTap: _openRepeatPicker,
                ),
                _ToolbarIconButton(
                  icon: CupertinoIcons.folder,
                  tooltip: '移动到',
                  active: todo.projectId != null || todo.areaId != null,
                  onTap: _openMovePicker,
                ),
                const Spacer(),
                _ToolbarIconButton(
                  icon: CupertinoIcons.trash,
                  tooltip: '删除',
                  active: false,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    final actions = ref.read(todoActionsProvider);
                    final todoId = todo.id;
                    actions.softDeleteTodo(todoId);
                    ref.read(expandedTodoIdProvider.notifier).collapse();
                    showUndoSnackBar(
                      context,
                      message: '已移入废纸篓',
                      onUndo: () => actions.restoreTodo(todoId),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final Color? textColor;
  final VoidCallback onTap;

  const _MetaChip({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: palette.pillBg,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: iconColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: textColor ?? palette.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolbarIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final Color? activeColor;
  final VoidCallback onTap;

  const _ToolbarIconButton({
    required this.icon,
    required this.tooltip,
    required this.active,
    this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            icon,
            size: 19,
            color: active
                ? (activeColor ?? ThingsColors.primaryBlue)
                : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _EditableChecklistRow extends StatefulWidget {
  final ChecklistItem item;
  final VoidCallback onToggle;
  final ValueChanged<String> onChangedTitle;
  final VoidCallback onDelete;
  final VoidCallback onSubmittedNext;

  const _EditableChecklistRow({
    super.key,
    required this.item,
    required this.onToggle,
    required this.onChangedTitle,
    required this.onDelete,
    required this.onSubmittedNext,
  });

  @override
  State<_EditableChecklistRow> createState() => _EditableChecklistRowState();
}

class _EditableChecklistRowState extends State<_EditableChecklistRow> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.item.title);
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) {
        _flush();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _EditableChecklistRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus && widget.item.title != _controller.text) {
      _controller.text = widget.item.title;
    }
  }

  void _flush() {
    _debounce?.cancel();
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      widget.onDelete();
    } else if (trimmed != widget.item.title) {
      widget.onChangedTitle(trimmed);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    final trimmed = _controller.text.trim();
    if (trimmed.isNotEmpty && trimmed != widget.item.title) {
      widget.onChangedTitle(trimmed);
    }
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final isDone = widget.item.isCompleted;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: [
          GestureDetector(
            onTap: widget.onToggle,
            child: Icon(
              isDone
                  ? CupertinoIcons.checkmark_circle_fill
                  : CupertinoIcons.circle,
              size: 17,
              color: isDone ? ThingsColors.primaryBlue : palette.checkboxBorder,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), _flush);
              },
              onSubmitted: (_) {
                _flush();
                widget.onSubmittedNext();
              },
              style: TextStyle(
                fontSize: 14,
                color: isDone ? palette.textMuted : palette.textPrimary,
                decoration: isDone ? TextDecoration.lineThrough : null,
              ),
              decoration: const InputDecoration(
                isCollapsed: true,
                contentPadding: EdgeInsets.symmetric(vertical: 3),
                border: InputBorder.none,
              ),
            ),
          ),
          InkWell(
            onTap: widget.onDelete,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 15,
                color: palette.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
