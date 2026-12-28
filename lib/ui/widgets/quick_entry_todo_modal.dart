import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/models/recurrence_rule.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/core/utils/natural_date_parser.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/ui/widgets/deadline_picker_sheet.dart';
import 'package:things_clone/ui/widgets/move_picker_sheet.dart';
import 'package:things_clone/ui/widgets/repeat_picker_sheet.dart';
import 'package:things_clone/ui/widgets/tag_picker_sheet.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';
import 'package:things_clone/ui/widgets/when_picker_sheet.dart';

/// Opens the signature Things 3 floating "New To-Do" quick-entry card modal.
/// Returns the created todo ID if saved, or null if dismissed.
Future<String?> showQuickEntryTodoModal(
  BuildContext context, {
  String initialTitle = '',
  String initialNotes = '',
  ScheduleType initialSchedule = ScheduleType.inbox,
  DateTime? initialStartDate,
  bool initialIsEvening = false,
  String? initialProjectId,
  String? initialAreaId,
  String? initialHeadingId,
  bool insertAtTop = true,
}) {
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭新建待办',
    barrierColor: Colors.black.withValues(alpha: 0.36),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return _QuickEntryTodoDialog(
        initialTitle: initialTitle,
        initialNotes: initialNotes,
        initialSchedule: initialSchedule,
        initialStartDate: initialStartDate,
        initialIsEvening: initialIsEvening,
        initialProjectId: initialProjectId,
        initialAreaId: initialAreaId,
        initialHeadingId: initialHeadingId,
        insertAtTop: insertAtTop,
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        ),
      );
    },
  );
}

class _QuickEntryTodoDialog extends ConsumerStatefulWidget {
  final String initialTitle;
  final String initialNotes;
  final ScheduleType initialSchedule;
  final DateTime? initialStartDate;
  final bool initialIsEvening;
  final String? initialProjectId;
  final String? initialAreaId;
  final String? initialHeadingId;
  final bool insertAtTop;

  const _QuickEntryTodoDialog({
    this.initialTitle = '',
    this.initialNotes = '',
    required this.initialSchedule,
    this.initialStartDate,
    this.initialIsEvening = false,
    this.initialProjectId,
    this.initialAreaId,
    this.initialHeadingId,
    this.insertAtTop = true,
  });

  @override
  ConsumerState<_QuickEntryTodoDialog> createState() =>
      _QuickEntryTodoDialogState();
}

class _QuickEntryTodoDialogState extends ConsumerState<_QuickEntryTodoDialog> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _checklistInputController =
      TextEditingController();
  final FocusNode _titleFocus = FocusNode();
  final FocusNode _checklistFocus = FocusNode();

  late ScheduleType _scheduleType;
  DateTime? _startDate;
  late bool _isEvening;
  DateTime? _reminderTime;
  DateTime? _deadline;
  RecurrenceRule? _recurrenceRule;
  String? _projectId;
  String? _areaId;
  String? _headingId;
  List<String> _tagIds = const [];
  final List<String> _checklistItems = [];
  bool _showChecklistInput = false;
  bool _saving = false;

  NaturalDateMatch? _titleDateSuggestion;
  String? _dismissedDatePhrase;

  @override
  void initState() {
    super.initState();
    _titleController.text = widget.initialTitle;
    _notesController.text = widget.initialNotes;
    if (widget.initialTitle.isNotEmpty) {
      _titleDateSuggestion = NaturalDateParser.parse(widget.initialTitle);
    }
    _scheduleType = widget.initialSchedule;
    _startDate = widget.initialStartDate != null
        ? ThingsDateUtils.dateOnly(widget.initialStartDate!)
        : null;
    _isEvening = widget.initialIsEvening;
    _projectId = widget.initialProjectId;
    _areaId = widget.initialAreaId;
    _headingId = widget.initialHeadingId;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _titleFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _checklistInputController.dispose();
    _titleFocus.dispose();
    _checklistFocus.dispose();
    super.dispose();
  }

  bool get _canSave =>
      _titleController.text.trim().isNotEmpty ||
      _notesController.text.trim().isNotEmpty ||
      _checklistItems.isNotEmpty;

  bool get _hasMetaChips =>
      _scheduleType == ScheduleType.scheduled ||
      _scheduleType == ScheduleType.someday ||
      _deadline != null ||
      _recurrenceRule != null ||
      _tagIds.isNotEmpty;

  void _onTitleChanged(String text) {
    final parsed = NaturalDateParser.parse(text);
    final next = (parsed != null && parsed.matchedText != _dismissedDatePhrase)
        ? parsed
        : null;
    setState(() {
      _titleDateSuggestion = next;
    });
  }

  void _applyTitleDateSuggestion() {
    final match = _titleDateSuggestion;
    if (match == null) return;
    HapticFeedback.selectionClick();
    final cleaned = match.stripFrom(_titleController.text);
    final updatedTitle = cleaned.isNotEmpty ? cleaned : _titleController.text;
    _titleController.text = updatedTitle;
    _titleController.selection =
        TextSelection.collapsed(offset: updatedTitle.length);
    setState(() {
      _titleDateSuggestion = null;
      _scheduleType = match.scheduleType;
      _startDate = match.startDate;
      _isEvening = match.isEvening;
      _reminderTime = match.reminderTime;
      if (match.recurrenceRule != null) {
        _recurrenceRule = match.recurrenceRule;
      }
    });
  }

  void _addDraftChecklistItem() {
    final text = _checklistInputController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _checklistItems.add(text);
      _checklistInputController.clear();
    });
    _checklistFocus.requestFocus();
  }

  Future<void> _openWhenPicker() async {
    final res = await showWhenPickerSheet(
      context,
      currentSchedule: _scheduleType,
      currentStartDate: _startDate,
      currentIsEvening: _isEvening,
      currentReminderTime: _reminderTime,
    );
    if (res != null && mounted) {
      setState(() {
        _scheduleType = res.scheduleType;
        _startDate = res.scheduleType == ScheduleType.scheduled
            ? res.startDate
            : null;
        _isEvening = res.scheduleType == ScheduleType.scheduled
            ? res.isEvening
            : false;
        _reminderTime = res.clearReminder
            ? null
            : (res.reminderTime ?? _reminderTime);
        if (res.recurrenceRule != null) {
          _recurrenceRule = res.recurrenceRule;
        }
      });
    }
  }

  Future<void> _openTagPicker() async {
    final res = await showTagPickerSheet(
      context,
      selectedTagIds: _tagIds,
    );
    if (res != null && mounted) {
      setState(() => _tagIds = res);
    }
  }

  Future<void> _openDeadlinePicker() async {
    final res = await showDeadlinePickerSheet(
      context,
      currentDeadline: _deadline,
    );
    if (res != null && mounted) {
      setState(() => _deadline = res.deadline);
    }
  }

  Future<void> _openRepeatPicker() async {
    final res = await showRepeatPickerSheet(
      context,
      currentRule: _recurrenceRule,
    );
    if (res != null && mounted) {
      setState(() {
        _recurrenceRule = res.rule;
        if (res.rule != null &&
            (_scheduleType != ScheduleType.scheduled || _startDate == null)) {
          _scheduleType = ScheduleType.scheduled;
          _startDate = ThingsDateUtils.today();
        }
      });
    }
  }

  Future<void> _openDestinationPicker() async {
    final res = await showMovePickerSheet(
      context,
      currentProjectId: _projectId,
      currentAreaId: _areaId,
      currentHeadingId: _headingId,
    );
    if (res != null && mounted) {
      setState(() {
        if (res.moveToInbox) {
          _projectId = null;
          _areaId = null;
          _headingId = null;
          _scheduleType = ScheduleType.inbox;
          _startDate = null;
          _isEvening = false;
          _reminderTime = null;
        } else {
          _projectId = res.projectId;
          _areaId = res.areaId;
          _headingId = res.headingId;
          if (_scheduleType == ScheduleType.inbox &&
              (_projectId != null || _areaId != null)) {
            _scheduleType = ScheduleType.anytime;
          }
        }
      });
    }
  }

  Future<void> _save() async {
    if (_saving || !_canSave) return;

    // Commit any typed but unsubmitted checklist draft line
    final pendingCheck = _checklistInputController.text.trim();
    if (pendingCheck.isNotEmpty) {
      _checklistItems.add(pendingCheck);
      _checklistInputController.clear();
    }

    setState(() => _saving = true);
    HapticFeedback.lightImpact();

    final createdId = await ref.read(todoActionsProvider).createTodo(
          title: _titleController.text.trim(),
          notes: _notesController.text,
          scheduleType: _scheduleType,
          startDate: _startDate,
          isEvening: _isEvening,
          reminderTime: _reminderTime,
          deadline: _deadline,
          recurrenceRule: _recurrenceRule,
          projectId: _projectId,
          areaId: _areaId,
          headingId: _headingId,
          tagIds: _tagIds,
          checklistTitles: _checklistItems,
          insertAtTop: widget.insertAtTop,
        );

    if (mounted) {
      Navigator.of(context).pop(createdId);
    }
  }

  Widget _buildWhenChip(ThingsPalette palette) {
    if (_scheduleType == ScheduleType.scheduled && _startDate != null) {
      final isToday = ThingsDateUtils.isTodayOrPast(_startDate);
      final icon = _isEvening
          ? CupertinoIcons.moon_fill
          : (isToday ? CupertinoIcons.star_fill : CupertinoIcons.calendar);
      final color = _isEvening
          ? ThingsColors.eveningIndigo
          : (isToday ? ThingsColors.todayYellow : ThingsColors.upcomingRed);
      final label = _isEvening
          ? '今晚'
          : ThingsDateUtils.formatShortDate(_startDate!);
      final reminderSuffix = _reminderTime != null
          ? ' · ${ThingsDateUtils.formatTime(_reminderTime!)}'
          : '';
      return _DraftMetaChip(
        icon: icon,
        iconColor: color,
        label: '$label$reminderSuffix',
        onTap: _openWhenPicker,
      );
    }
    if (_scheduleType == ScheduleType.someday) {
      return _DraftMetaChip(
        icon: CupertinoIcons.archivebox_fill,
        iconColor: ThingsColors.somedayTan,
        label: '某天',
        onTap: _openWhenPicker,
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildDestinationIndicator(ThingsPalette palette) {
    final projects = ref.watch(projectsWithStatsProvider);
    final areas = ref.watch(areasWithProjectsProvider);
    final headings = ref.watch(headingsStreamProvider).value ?? const [];

    Widget leading;
    String label;

    if (_projectId != null) {
      final proj = projects
          .where((p) => p.project.id == _projectId)
          .cast<ProjectWithStats?>()
          .firstOrNull;
      final heading = _headingId != null
          ? headings
              .where((h) => h.id == _headingId)
              .cast<Heading?>()
              .firstOrNull
          : null;
      leading = ProjectPieChart(
        progress: proj?.progress ?? 0,
        size: 17,
        isSomeday: proj?.project.scheduleType == ScheduleType.someday,
      );
      label = proj?.project.title ?? '项目';
      if (heading != null) {
        label = '$label › ${heading.title}';
      }
    } else if (_areaId != null) {
      final area = areas
          .where((a) => a.area.id == _areaId)
          .cast<AreaWithProjects?>()
          .firstOrNull;
      leading = const AreaBoxIcon(size: 17);
      label = area?.area.title ?? '领域';
    } else if (_scheduleType == ScheduleType.scheduled && _startDate != null) {
      final isToday = ThingsDateUtils.isTodayOrPast(_startDate);
      leading = ThingsSmartListIcon(
        type: isToday ? SmartListType.today : SmartListType.upcoming,
        size: 18,
      );
      label = _isEvening
          ? '今晚'
          : (isToday
              ? '今天'
              : ThingsDateUtils.formatShortDate(_startDate!));
    } else if (_scheduleType == ScheduleType.someday) {
      leading = const ThingsSmartListIcon(
        type: SmartListType.someday,
        size: 18,
      );
      label = '某天';
    } else if (_scheduleType == ScheduleType.anytime) {
      leading = const ThingsSmartListIcon(
        type: SmartListType.anytime,
        size: 18,
      );
      label = '随时';
    } else {
      leading = Icon(
        CupertinoIcons.tray,
        size: 19,
        color: palette.textSecondary,
      );
      label = '收件箱';
    }

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: _openDestinationPicker,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allTags = ref.watch(tagsStreamProvider).value ?? const [];
    final selectedTags =
        allTags.where((t) => _tagIds.contains(t.id)).toList();

    final keyboardBottom = MediaQuery.viewInsetsOf(context).bottom;
    final footerBg = isDark
        ? const Color(0xFF23252A)
        : const Color(0xFFF6F7F9);

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          SafeArea(
            child: AnimatedPadding(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.fromLTRB(
                10,
                14,
                10,
                keyboardBottom > 0 ? keyboardBottom + 10 : 24,
              ),
              child: Align(
                alignment: keyboardBottom > 0
                    ? Alignment.bottomCenter
                    : const Alignment(0, -0.18),
                child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 520,
                maxHeight: MediaQuery.sizeOf(context).height * 0.78,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: palette.cardBg,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.18),
                      blurRadius: 30,
                      spreadRadius: 1,
                      offset: const Offset(0, 12),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Upper pure-white editor area
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 15, 14, 10),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Row 1: Checkbox + Autofocused Title + Circular Close (X)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: IgnorePointer(
                                    child: ThingsCheckbox(
                                      isCompleted: false,
                                      isDashed:
                                          _scheduleType == ScheduleType.someday,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: TextField(
                                      controller: _titleController,
                                      focusNode: _titleFocus,
                                      maxLines: null,
                                      textInputAction: TextInputAction.done,
                                      cursorColor: ThingsColors.primaryBlue,
                                      onChanged: _onTitleChanged,
                                      onSubmitted: (_) {
                                        if (_canSave) _save();
                                      },
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w500,
                                        color: palette.textPrimary,
                                        height: 1.32,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: '新待办事项',
                                        hintStyle: TextStyle(
                                          color: palette.textMuted,
                                          fontWeight: FontWeight.w400,
                                        ),
                                        isCollapsed: true,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          vertical: 3,
                                        ),
                                        border: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => Navigator.of(context).pop(),
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: palette.pillBg,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 17,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            // Smart natural-language date/time suggestion pill
                            if (_titleDateSuggestion != null)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 34,
                                  top: 6,
                                  bottom: 2,
                                ),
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
                                          color: ThingsColors.primaryBlue
                                              .withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(8),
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

                            // Row 2: Airy Notes field (matching Things 3 screenshot)
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 34,
                                right: 24,
                                top: 6,
                              ),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: (_showChecklistInput ||
                                          _checklistItems.isNotEmpty ||
                                          _hasMetaChips)
                                      ? 46
                                      : 104,
                                ),
                                child: TextField(
                                  controller: _notesController,
                                  maxLines: null,
                                  onChanged: (_) => setState(() {}),
                                  cursorColor: ThingsColors.primaryBlue,
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: palette.textSecondary,
                                    height: 1.45,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: '备注',
                                    hintStyle: TextStyle(
                                      color: palette.textMuted,
                                      fontSize: 15,
                                    ),
                                    isCollapsed: true,
                                    contentPadding:
                                        const EdgeInsets.symmetric(vertical: 2),
                                    border: InputBorder.none,
                                  ),
                                ),
                              ),
                            ),

                            // Row 3: Draft Checklist Items
                            if (_checklistItems.isNotEmpty ||
                                _showChecklistInput) ...[
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 34,
                                  right: 4,
                                ),
                                child: Column(
                                  children: [
                                    for (int i = 0;
                                        i < _checklistItems.length;
                                        i++)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 3,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              CupertinoIcons.circle,
                                              size: 16,
                                              color: palette.checkboxBorder,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _checklistItems[i],
                                                style: TextStyle(
                                                  fontSize: 14.5,
                                                  color: palette.textPrimary,
                                                ),
                                              ),
                                            ),
                                            GestureDetector(
                                              onTap: () {
                                                setState(() {
                                                  _checklistItems.removeAt(i);
                                                });
                                              },
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.all(4),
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
                                    if (_showChecklistInput)
                                      Row(
                                        children: [
                                          Icon(
                                            CupertinoIcons.circle,
                                            size: 16,
                                            color: palette.checkboxBorder,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: TextField(
                                              controller:
                                                  _checklistInputController,
                                              focusNode: _checklistFocus,
                                              textInputAction:
                                                  TextInputAction.done,
                                              onSubmitted: (_) =>
                                                  _addDraftChecklistItem(),
                                              style: TextStyle(
                                                fontSize: 14.5,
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
                                                    const EdgeInsets.symmetric(
                                                  vertical: 5,
                                                ),
                                                border: InputBorder.none,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                              minWidth: 28,
                                              minHeight: 28,
                                            ),
                                            icon: const Icon(
                                              Icons.add_circle_outline,
                                              size: 18,
                                              color: ThingsColors.primaryBlue,
                                            ),
                                            onPressed: _addDraftChecklistItem,
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ],

                            // Row 4: Metadata Chips
                            if (_hasMetaChips) ...[
                              const SizedBox(height: 8),
                              Padding(
                                padding: const EdgeInsets.only(left: 34),
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    _buildWhenChip(palette),
                                    if (_deadline != null)
                                      _DraftMetaChip(
                                        icon: CupertinoIcons.flag_fill,
                                        iconColor:
                                            ThingsDateUtils.isDeadlineUrgent(
                                                    _deadline!)
                                                ? ThingsColors.deadlineRed
                                                : palette.textSecondary,
                                        label: ThingsDateUtils
                                            .formatDeadlineBadge(_deadline!),
                                        textColor:
                                            ThingsDateUtils.isDeadlineUrgent(
                                                    _deadline!)
                                                ? ThingsColors.deadlineRed
                                                : null,
                                        onTap: _openDeadlinePicker,
                                      ),
                                    if (_recurrenceRule != null)
                                      _DraftMetaChip(
                                        icon: CupertinoIcons.repeat,
                                        iconColor: ThingsColors.repeatBlue,
                                        label: _recurrenceRule!.describe(),
                                        onTap: _openRepeatPicker,
                                      ),
                                    for (final tag in selectedTags)
                                      _DraftMetaChip(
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

                            // Row 5: Right-aligned subtle Things 3 action icons
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                _CardActionIcon(
                                  icon: CupertinoIcons.calendar,
                                  tooltip: '何时',
                                  active: _scheduleType ==
                                          ScheduleType.scheduled ||
                                      _scheduleType == ScheduleType.someday,
                                  onTap: _openWhenPicker,
                                ),
                                _CardActionIcon(
                                  icon: CupertinoIcons.tag,
                                  tooltip: '标签',
                                  active: _tagIds.isNotEmpty,
                                  onTap: _openTagPicker,
                                ),
                                _CardActionIcon(
                                  icon: CupertinoIcons.list_bullet,
                                  tooltip: '子清单',
                                  active: _checklistItems.isNotEmpty ||
                                      _showChecklistInput,
                                  onTap: () {
                                    setState(() => _showChecklistInput = true);
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                      if (mounted) {
                                        _checklistFocus.requestFocus();
                                      }
                                    });
                                  },
                                ),
                                _CardActionIcon(
                                  icon: CupertinoIcons.flag,
                                  tooltip: '截止日期',
                                  active: _deadline != null,
                                  activeColor: ThingsColors.deadlineRed,
                                  onTap: _openDeadlinePicker,
                                ),
                                _CardActionIcon(
                                  icon: CupertinoIcons.repeat,
                                  tooltip: '重复',
                                  active: _recurrenceRule != null,
                                  onTap: _openRepeatPicker,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Subtle divider + two-tone Things 3 footer bar
                    Divider(height: 0.7, color: palette.divider),
                    Container(
                      color: footerBg,
                      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                      child: Row(
                        children: [
                          _buildDestinationIndicator(palette),
                          const Spacer(),
                          AnimatedOpacity(
                            opacity: _canSave ? 1.0 : 0.45,
                            duration: const Duration(milliseconds: 140),
                            child: GestureDetector(
                              onTap: _canSave ? _save : null,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: ThingsColors.primaryBlue,
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: _canSave
                                      ? [
                                          BoxShadow(
                                            color: ThingsColors.primaryBlue
                                                .withValues(alpha: 0.30),
                                            blurRadius: 10,
                                            offset: const Offset(0, 3),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: const Text(
                                  '保存',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
        ],
      ),
    );
  }
}

class _DraftMetaChip extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final Color? textColor;
  final VoidCallback onTap;

  const _DraftMetaChip({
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

class _CardActionIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final Color? activeColor;
  final VoidCallback onTap;

  const _CardActionIcon({
    required this.icon,
    required this.tooltip,
    required this.active,
    this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      constraints: const BoxConstraints(minWidth: 38, minHeight: 34),
      icon: Icon(
        icon,
        size: 20,
        color: active
            ? (activeColor ?? ThingsColors.primaryBlue)
            : palette.textMuted,
      ),
      onPressed: onTap,
    );
  }
}
