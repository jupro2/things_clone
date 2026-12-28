import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/date_utils.dart';
import 'package:things_clone/core/utils/sort_order.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/widgets/deadline_picker_sheet.dart';
import 'package:things_clone/ui/widgets/drag_edge_scroller.dart';
import 'package:things_clone/ui/widgets/magic_plus_button.dart';
import 'package:things_clone/ui/widgets/multi_select_bar.dart';
import 'package:things_clone/ui/widgets/pull_to_quick_find.dart';
import 'package:things_clone/ui/widgets/quick_add_fab.dart';
import 'package:things_clone/ui/widgets/quick_entry_todo_modal.dart';
import 'package:things_clone/ui/widgets/smart_notes_view.dart';
import 'package:things_clone/ui/widgets/tag_filter_bar.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';
import 'package:things_clone/ui/widgets/todo_row.dart';
import 'package:things_clone/ui/widgets/undo_snackbar.dart';

/// Authentic Things 3 Project Detail Screen with Pie Chart progress, editable notes,
/// blue Heading sections, and collapsible logged-items footer.
class ProjectScreen extends ConsumerStatefulWidget {
  final String projectId;

  const ProjectScreen({super.key, required this.projectId});

  @override
  ConsumerState<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends ConsumerState<ProjectScreen> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final FocusNode _notesFocus = FocusNode();
  final ScrollController _scrollController = ScrollController();
  bool _initializedText = false;
  bool _editingNotes = false;
  bool _showLogged = false;
  bool _showCompactTitle = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _notesFocus.addListener(() {
      if (!_notesFocus.hasFocus && mounted) {
        setState(() {
          _editingNotes = _notesController.text.trim().isEmpty;
        });
      }
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final show = _scrollController.offset > 44;
    if (show != _showCompactTitle) {
      setState(() => _showCompactTitle = show);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.removeListener(_onScroll);
    _titleController.dispose();
    _notesController.dispose();
    _notesFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _syncControllers(Project project) {
    if (!_initializedText) {
      _titleController.text = project.title;
      _notesController.text = project.notes;
      _editingNotes = project.notes.trim().isEmpty;
      _initializedText = true;
    }
  }

  void _scheduleSave(Project project) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      ref.read(todoActionsProvider).updateProject(
            project.id,
            title: _titleController.text.trim().isEmpty
                ? project.title
                : _titleController.text.trim(),
            notes: _notesController.text,
          );
    });
  }

  Future<void> _addHeading() async {
    final controller = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建标题分组'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: '输入标题名称...'),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('创建'),
          ),
        ],
      ),
    );
    if (title != null && title.trim().isNotEmpty) {
      await ref
          .read(todoActionsProvider)
          .createHeading(widget.projectId, title.trim());
    }
  }

  Future<void> _renameHeading(Heading heading) async {
    final controller = TextEditingController(text: heading.title);
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名标题'),
        content: TextField(
          controller: controller,
          autofocus: true,
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (title != null && title.trim().isNotEmpty) {
      await ref
          .read(todoActionsProvider)
          .renameHeading(heading.id, title.trim());
    }
  }

  Future<void> _openQuickEntryInProject({String? headingId}) async {
    ref.read(expandedTodoIdProvider.notifier).collapse();
    await showQuickEntryTodoModal(
      context,
      initialSchedule: ScheduleType.anytime,
      initialProjectId: widget.projectId,
      initialHeadingId: headingId,
      insertAtTop: false,
    );
  }

  Future<void> _createTodoInProject({
    String? headingId,
    double? customSortOrder,
  }) async {
    final newId = await ref.read(todoActionsProvider).createTodo(
          projectId: widget.projectId,
          headingId: headingId,
          scheduleType: ScheduleType.anytime,
          customSortOrder: customSortOrder,
        );
    ref.read(expandedTodoIdProvider.notifier).expand(newId);
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final projects = ref.watch(projectsWithStatsProvider);
    final projectStats = projects
        .where((p) => p.project.id == widget.projectId)
        .cast<ProjectWithStats?>()
        .firstOrNull;

    if (projectStats == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('项目不存在或已完成')),
      );
    }

    final project = projectStats.project;
    _syncControllers(project);

    final headings = ref.watch(projectHeadingsProvider(widget.projectId));
    final allActiveTodos = ref.watch(projectTodosProvider(widget.projectId));
    final completedTodos =
        ref.watch(projectCompletedTodosProvider(widget.projectId));

    final scopeKey = 'proj_${widget.projectId}';
    final selectedTagId = ref.watch(tagFilterMapProvider)[scopeKey];

    final usedTags = <String, Tag>{};
    for (final item in allActiveTodos) {
      for (final tag in item.tags) {
        usedTags[tag.id] = tag;
      }
    }

    final activeTodos = selectedTagId == null
        ? allActiveTodos
        : allActiveTodos
            .where((t) => t.tags.any((tag) => tag.id == selectedTagId))
            .toList();

    final ungroupedTodos =
        activeTodos.where((t) => t.todo.headingId == null).toList();
    final multiSelect = ref.watch(multiSelectProvider);
    final hasExpanded = ref.watch(expandedTodoIdProvider) != null;

    return PopScope(
      canPop: !multiSelect.active && !hasExpanded,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (multiSelect.active) {
          ref.read(multiSelectProvider.notifier).exit();
        } else if (hasExpanded) {
          FocusScope.of(context).unfocus();
          ref.read(expandedTodoIdProvider.notifier).collapse();
        }
      },
      child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        FocusScope.of(context).unfocus();
        ref.read(expandedTodoIdProvider.notifier).collapse();
      },
      child: Scaffold(
        backgroundColor: palette.listBg,
        appBar: AppBar(
          leading: IconButton(
            icon: Icon(
              multiSelect.active ? Icons.close_rounded : CupertinoIcons.back,
            ),
            onPressed: () {
              if (multiSelect.active) {
                ref.read(multiSelectProvider.notifier).exit();
                return;
              }
              ref.read(expandedTodoIdProvider.notifier).collapse();
              Navigator.of(context).pop();
            },
          ),
          title: multiSelect.active
              ? Text(
                  '已选 ${multiSelect.selectedIds.length} 项',
                  style: ThingsTypography.compactTitle(palette.textPrimary),
                )
              : AnimatedOpacity(
                  opacity: _showCompactTitle ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ProjectPieChart(
                        progress: projectStats.progress,
                        size: 18,
                        isSomeday: project.scheduleType == ScheduleType.someday,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          project.title,
                          overflow: TextOverflow.ellipsis,
                          style: ThingsTypography.compactTitle(
                            palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          bottom: _showCompactTitle
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(0.7),
                  child: Divider(height: 0.7, color: palette.divider),
                )
              : null,
          actions: [
            if (multiSelect.active) ...[
              TextButton(
                onPressed: () => ref
                    .read(multiSelectProvider.notifier)
                    .selectAll(activeTodos.map((e) => e.todo.id)),
                child: const Text('全选'),
              ),
              TextButton(
                onPressed: () => ref.read(multiSelectProvider.notifier).exit(),
                child: const Text(
                  '完成',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ] else ...[
              if (activeTodos.isNotEmpty)
                IconButton(
                  tooltip: '多选批量操作',
                  icon: const Icon(
                    CupertinoIcons.checkmark_alt_circle,
                    size: 22,
                  ),
                  onPressed: () {
                    ref.read(expandedTodoIdProvider.notifier).collapse();
                    ref.read(multiSelectProvider.notifier).enter();
                  },
                ),
              IconButton(
                tooltip: '新建标题分组',
                icon: const Icon(CupertinoIcons.text_badge_plus, size: 22),
                onPressed: _addHeading,
              ),
              PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'deadline') {
                  final res = await showDeadlinePickerSheet(
                    context,
                    currentDeadline: project.deadline,
                  );
                  if (res != null) {
                    await ref.read(todoActionsProvider).updateProject(
                          project.id,
                          deadline: res.deadline,
                          clearDeadline: res.deadline == null,
                        );
                  }
                } else if (value == 'someday') {
                  final isSomeday =
                      project.scheduleType == ScheduleType.someday;
                  await ref.read(todoActionsProvider).updateProject(
                        project.id,
                        scheduleType: isSomeday
                            ? ScheduleType.anytime
                            : ScheduleType.someday,
                      );
                } else if (value == 'complete') {
                  final actions = ref.read(todoActionsProvider);
                  final pid = project.id;
                  await actions.completeProject(pid);
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    showUndoSnackBar(
                      context,
                      message: '已完成项目「${project.title}」',
                      onUndo: () => actions.restoreProject(pid),
                    );
                  }
                } else if (value == 'delete') {
                  final actions = ref.read(todoActionsProvider);
                  final pid = project.id;
                  await actions.softDeleteProject(pid);
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    showUndoSnackBar(
                      context,
                      message: '已删除项目「${project.title}」',
                      onUndo: () => actions.restoreProject(pid),
                    );
                  }
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'deadline',
                  child: Text('设置截止日期'),
                ),
                PopupMenuItem(
                  value: 'someday',
                  child: Text(
                    project.scheduleType == ScheduleType.someday
                        ? '移出「某天」'
                        : '搁置到「某天」',
                  ),
                ),
                const PopupMenuItem(
                  value: 'complete',
                  child: Text('完成项目'),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    '删除项目',
                    style: TextStyle(color: ThingsColors.deadlineRed),
                  ),
                ),
              ],
            ),
            ],
          ],
        ),
        floatingActionButton: multiSelect.active
            ? null
            : QuickAddFab(
                enableMagicDrag: true,
                onPressed: () => _openQuickEntryInProject(),
              ),
        bottomNavigationBar:
            multiSelect.active ? const MultiSelectActionBar() : null,
        body: DragEdgeAutoScroller(
          controller: _scrollController,
          child: PullToQuickFindWrapper(
            child: ListView(
              controller: _scrollController,
              physics: PullToQuickFindWrapper.physics,
              padding: const EdgeInsets.only(bottom: 100),
          children: [
            // Project Header: Large Pie Ring + Editable Title
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ProjectPieChart(
                    progress: projectStats.progress,
                    size: 27,
                    isSomeday: project.scheduleType == ScheduleType.someday,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: TextField(
                      controller: _titleController,
                      onChanged: (_) => _scheduleSave(project),
                      style: ThingsTypography.largeTitle(palette.textPrimary)
                          .copyWith(fontSize: 25),
                      decoration: const InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: '项目名称',
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Project Notes (clickable links & lightweight Markdown when unfocused)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 8),
              child: (!_editingNotes && _notesController.text.trim().isNotEmpty)
                  ? SmartNotesView(
                      text: _notesController.text,
                      baseStyle: TextStyle(
                        fontSize: 14.5,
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
                      onChanged: (_) => _scheduleSave(project),
                      style: TextStyle(
                        fontSize: 14.5,
                        color: palette.textSecondary,
                        height: 1.45,
                      ),
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: '备注',
                        hintStyle: TextStyle(color: palette.textMuted),
                      ),
                    ),
            ),

            // Project Meta row (Area badge, Deadline, Someday)
            if (projectStats.area != null ||
                project.deadline != null ||
                project.scheduleType == ScheduleType.someday)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (projectStats.area != null)
                      _SmallBadge(
                        icon: CupertinoIcons.cube,
                        color: ThingsColors.areaGray,
                        text: projectStats.area!.title,
                      ),
                    if (project.scheduleType == ScheduleType.someday)
                      const _SmallBadge(
                        icon: CupertinoIcons.archivebox_fill,
                        color: ThingsColors.somedayTan,
                        text: '某天',
                      ),
                    if (project.deadline != null)
                      _SmallBadge(
                        icon: CupertinoIcons.flag_fill,
                        color:
                            ThingsDateUtils.isDeadlineUrgent(project.deadline!)
                                ? ThingsColors.deadlineRed
                                : ThingsColors.areaGray,
                        text: ThingsDateUtils.formatDeadlineBadge(
                            project.deadline!),
                      ),
                  ],
                ),
              ),

            TagFilterBar(
              scopeKey: scopeKey,
              availableTags: usedTags.values.toList(),
            ),
            const SizedBox(height: 6),

            // Ungrouped todos with cross-heading drag & Magic Plus drop slots
            UnifiedDropSlot(
              isExpandedEmptyZone: ungroupedTodos.isEmpty && headings.isEmpty,
              magicLabel: '松手在项目顶部新建待办',
              todoMoveLabel: '松手移到未分组顶部',
              onMagicDrop: () => _createTodoInProject(
                customSortOrder: ungroupedTodos.isNotEmpty
                    ? SortOrderUtils.between(
                        null,
                        ungroupedTodos.first.todo.sortOrder,
                      )
                    : null,
              ),
              onTodoDrop: (todoId) {
                final order = ungroupedTodos.isNotEmpty
                    ? SortOrderUtils.between(
                        null,
                        ungroupedTodos.first.todo.sortOrder,
                      )
                    : SortOrderUtils.step;
                ref.read(todoActionsProvider).moveTodoWithinProject(
                      todoId,
                      headingId: null,
                      newSortOrder: order,
                    );
              },
            ),
            for (int i = 0; i < ungroupedTodos.length; i++) ...[
              DraggableTodoCard(
                key: ValueKey('drag_proj_${ungroupedTodos[i].todo.id}'),
                item: ungroupedTodos[i],
                child: TodoRow(
                  key: ValueKey(ungroupedTodos[i].todo.id),
                  item: ungroupedTodos[i],
                  showContextLabel: false,
                  showScheduleBadge: true,
                ),
              ),
              UnifiedDropSlot(
                magicLabel: '松手插入到此处',
                todoMoveLabel: '松手移到此处',
                onMagicDrop: () => _createTodoInProject(
                  customSortOrder: SortOrderUtils.between(
                    ungroupedTodos[i].todo.sortOrder,
                    i + 1 < ungroupedTodos.length
                        ? ungroupedTodos[i + 1].todo.sortOrder
                        : null,
                  ),
                ),
                onTodoDrop: (todoId) {
                  if (todoId == ungroupedTodos[i].todo.id) return;
                  final order = SortOrderUtils.between(
                    ungroupedTodos[i].todo.sortOrder,
                    i + 1 < ungroupedTodos.length
                        ? ungroupedTodos[i + 1].todo.sortOrder
                        : null,
                  );
                  ref.read(todoActionsProvider).moveTodoWithinProject(
                        todoId,
                        headingId: null,
                        newSortOrder: order,
                      );
                },
              ),
            ],

            // Headings + their todos with per-heading cross-drag & Magic Plus drop slots
            for (final heading in headings) ...[
              _HeadingHeader(
                heading: heading,
                onAddTodo: () =>
                    _openQuickEntryInProject(headingId: heading.id),
                onRename: () => _renameHeading(heading),
                onDelete: () =>
                    ref.read(todoActionsProvider).deleteHeading(heading.id),
              ),
              ...() {
                final hTodos = activeTodos
                    .where((t) => t.todo.headingId == heading.id)
                    .toList();
                return <Widget>[
                  UnifiedDropSlot(
                    isExpandedEmptyZone: hTodos.isEmpty,
                    magicLabel: '松手添加到「${heading.title}」',
                    todoMoveLabel: '松手移入「${heading.title}」',
                    onMagicDrop: () => _createTodoInProject(
                      headingId: heading.id,
                      customSortOrder: hTodos.isNotEmpty
                          ? SortOrderUtils.between(
                              null,
                              hTodos.first.todo.sortOrder,
                            )
                          : null,
                    ),
                    onTodoDrop: (todoId) {
                      final order = hTodos.isNotEmpty
                          ? SortOrderUtils.between(
                              null,
                              hTodos.first.todo.sortOrder,
                            )
                          : SortOrderUtils.step;
                      ref.read(todoActionsProvider).moveTodoWithinProject(
                            todoId,
                            headingId: heading.id,
                            newSortOrder: order,
                          );
                    },
                  ),
                  for (int i = 0; i < hTodos.length; i++) ...[
                    DraggableTodoCard(
                      key: ValueKey('drag_h_${hTodos[i].todo.id}'),
                      item: hTodos[i],
                      child: TodoRow(
                        key: ValueKey(hTodos[i].todo.id),
                        item: hTodos[i],
                        showContextLabel: false,
                        showScheduleBadge: true,
                      ),
                    ),
                    UnifiedDropSlot(
                      magicLabel: '松手插入「${heading.title}」',
                      todoMoveLabel: '松手移到「${heading.title}」此处',
                      onMagicDrop: () => _createTodoInProject(
                        headingId: heading.id,
                        customSortOrder: SortOrderUtils.between(
                          hTodos[i].todo.sortOrder,
                          i + 1 < hTodos.length
                              ? hTodos[i + 1].todo.sortOrder
                              : null,
                        ),
                      ),
                      onTodoDrop: (todoId) {
                        if (todoId == hTodos[i].todo.id) return;
                        final order = SortOrderUtils.between(
                          hTodos[i].todo.sortOrder,
                          i + 1 < hTodos.length
                              ? hTodos[i + 1].todo.sortOrder
                              : null,
                        );
                        ref.read(todoActionsProvider).moveTodoWithinProject(
                              todoId,
                              headingId: heading.id,
                              newSortOrder: order,
                            );
                      },
                    ),
                  ],
                ];
              }(),
            ],

            // Special Magic Plus drop slot to create a new Heading
            MagicPlusDropSlot(
              isExpandedEmptyZone: true,
              label: '松手新建分组标题（Heading）',
              onDrop: _addHeading,
            ),

            if (activeTodos.isEmpty && headings.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 42),
                child: Center(
                  child: Text(
                    '点击右下角「+」添加项目待办',
                    style: TextStyle(color: palette.textMuted, fontSize: 14.5),
                  ),
                ),
              ),

            // Collapsible logged items section (signature Things 3)
            if (completedTodos.isNotEmpty) ...[
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _showLogged = !_showLogged),
                    child: Text(
                      _showLogged
                          ? '隐藏已记录的 ${completedTodos.length} 项'
                          : '显示已记录的 ${completedTodos.length} 项',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              if (_showLogged)
                for (final item in completedTodos)
                  TodoRow(
                    key: ValueKey('done_${item.todo.id}'),
                    item: item,
                    showContextLabel: false,
                    showCompletedDate: true,
                  ),
            ],
          ],
        ),
        ),
        ),
      ),
      ),
    );
  }
}

class _HeadingHeader extends StatelessWidget {
  final Heading heading;
  final VoidCallback onAddTodo;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _HeadingHeader({
    required this.heading,
    required this.onAddTodo,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 8, 4),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: onRename,
                  child: Text(
                    heading.title,
                    style: ThingsTypography.sectionHeading(palette.headingBlue),
                  ),
                ),
              ),
              IconButton(
                tooltip: '在此标题下新建待办',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: palette.textMuted,
                ),
                onPressed: onAddTodo,
              ),
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_horiz,
                  size: 18,
                  color: palette.textMuted,
                ),
                onSelected: (v) {
                  if (v == 'rename') onRename();
                  if (v == 'delete') onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('重命名标题')),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      '删除标题',
                      style: TextStyle(color: ThingsColors.deadlineRed),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Divider(height: 0.7, color: palette.divider),
        ],
      ),
    );
  }
}

class _SmallBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _SmallBadge({
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: palette.pillBg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
