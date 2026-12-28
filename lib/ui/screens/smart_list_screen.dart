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
import 'package:things_clone/ui/widgets/calendar_events_banner.dart';
import 'package:things_clone/ui/widgets/drag_edge_scroller.dart';
import 'package:things_clone/ui/widgets/magic_plus_button.dart';
import 'package:things_clone/ui/widgets/multi_select_bar.dart';
import 'package:things_clone/ui/widgets/pull_to_quick_find.dart';
import 'package:things_clone/ui/widgets/quick_add_fab.dart';
import 'package:things_clone/ui/widgets/quick_entry_todo_modal.dart';
import 'package:things_clone/ui/widgets/tag_filter_bar.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';
import 'package:things_clone/ui/widgets/todo_row.dart';

/// Unified screen for Inbox, Today (+ This Evening with cross-section drag & calendar),
/// Anytime, Someday, Logbook, and Trash.
class SmartListScreen extends ConsumerStatefulWidget {
  final SmartListType type;

  const SmartListScreen({super.key, required this.type});

  @override
  ConsumerState<SmartListScreen> createState() => _SmartListScreenState();
}

class _SmartListScreenState extends ConsumerState<SmartListScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _showCompactTitle = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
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
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _openQuickEntryModal() async {
    ref.read(expandedTodoIdProvider.notifier).collapse();
    switch (widget.type) {
      case SmartListType.inbox:
        await showQuickEntryTodoModal(
          context,
          initialSchedule: ScheduleType.inbox,
        );
        break;
      case SmartListType.today:
        await showQuickEntryTodoModal(
          context,
          initialSchedule: ScheduleType.scheduled,
          initialStartDate: ThingsDateUtils.today(),
        );
        break;
      case SmartListType.anytime:
        await showQuickEntryTodoModal(
          context,
          initialSchedule: ScheduleType.anytime,
        );
        break;
      case SmartListType.someday:
        await showQuickEntryTodoModal(
          context,
          initialSchedule: ScheduleType.someday,
        );
        break;
      default:
        break;
    }
  }

  Future<void> _createTodoForList({
    double? customSortOrder,
    bool isEvening = false,
  }) async {
    final actions = ref.read(todoActionsProvider);
    final today = ThingsDateUtils.today();
    final String newId;

    switch (widget.type) {
      case SmartListType.inbox:
        newId = await actions.createTodo(
          scheduleType: ScheduleType.inbox,
          insertAtTop: customSortOrder == null,
          customSortOrder: customSortOrder,
        );
        break;
      case SmartListType.today:
        newId = await actions.createTodo(
          scheduleType: ScheduleType.scheduled,
          startDate: today,
          isEvening: isEvening,
          insertAtTop: customSortOrder == null,
          customSortOrder: customSortOrder,
        );
        break;
      case SmartListType.anytime:
        newId = await actions.createTodo(
          scheduleType: ScheduleType.anytime,
          insertAtTop: customSortOrder == null,
          customSortOrder: customSortOrder,
        );
        break;
      case SmartListType.someday:
        newId = await actions.createTodo(
          scheduleType: ScheduleType.someday,
          insertAtTop: customSortOrder == null,
          customSortOrder: customSortOrder,
        );
        break;
      default:
        return;
    }
    ref.read(expandedTodoIdProvider.notifier).expand(newId);
  }

  List<TodoWithDetails> _applyTagFilter(
    List<TodoWithDetails> list,
    String? selectedTagId,
  ) {
    if (selectedTagId == null) return list;
    return list
        .where((item) => item.tags.any((t) => t.id == selectedTagId))
        .toList();
  }

  List<Tag> _collectUsedTags(List<TodoWithDetails> items) {
    final map = <String, Tag>{};
    for (final item in items) {
      for (final tag in item.tags) {
        map[tag.id] = tag;
      }
    }
    return map.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final type = widget.type;
    final scopeKey = 'smart_${type.name}';
    final selectedTagId = ref.watch(tagFilterMapProvider)[scopeKey];
    final multiSelect = ref.watch(multiSelectProvider);
    final canAdd = type == SmartListType.inbox ||
        type == SmartListType.today ||
        type == SmartListType.anytime ||
        type == SmartListType.someday;

    final currentListIds = switch (type) {
      SmartListType.inbox =>
        ref.watch(inboxTodosProvider).map((e) => e.todo.id).toList(),
      SmartListType.today =>
        ref.watch(todayTodosProvider).map((e) => e.todo.id).toList(),
      SmartListType.anytime =>
        ref.watch(anytimeTodosProvider).map((e) => e.todo.id).toList(),
      SmartListType.someday =>
        ref.watch(somedayTodosProvider).map((e) => e.todo.id).toList(),
      _ => const <String>[],
    };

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
                        ThingsSmartListIcon(type: type, size: 19),
                        const SizedBox(width: 7),
                        Text(
                          ThingsSmartListIcon.titleFor(type),
                          style: ThingsTypography.compactTitle(
                            palette.textPrimary,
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
                      .selectAll(currentListIds),
                  child: const Text('全选'),
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(multiSelectProvider.notifier).exit(),
                  child: const Text(
                    '完成',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ] else if (canAdd && currentListIds.isNotEmpty)
                IconButton(
                  tooltip: '多选批量操作',
                  icon:
                      const Icon(CupertinoIcons.checkmark_alt_circle, size: 22),
                  onPressed: () {
                    ref.read(expandedTodoIdProvider.notifier).collapse();
                    ref.read(multiSelectProvider.notifier).enter();
                  },
                ),
              if (type == SmartListType.trash)
                TextButton(
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('清空废纸篓？'),
                        content:
                            const Text('此操作将永久删除废纸篓中的所有项目和待办，无法撤销。'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('取消'),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: ThingsColors.deadlineRed,
                            ),
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: const Text('清空'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      await ref.read(todoActionsProvider).emptyTrash();
                    }
                  },
                  child: const Text(
                    '清空废纸篓',
                    style: TextStyle(color: ThingsColors.deadlineRed),
                  ),
                ),
            ],
          ),
          floatingActionButton: (canAdd && !multiSelect.active)
              ? QuickAddFab(
                  enableMagicDrag: true,
                  onPressed: _openQuickEntryModal,
                )
              : null,
          bottomNavigationBar:
              multiSelect.active ? const MultiSelectActionBar() : null,
          body: _buildBody(context, palette, scopeKey, selectedTagId),
        ),
      ),
    );
  }

  Widget _buildHeader(ThingsPalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
      child: Row(
        children: [
          ThingsSmartListIcon(type: widget.type, size: 26),
          const SizedBox(width: 10),
          Text(
            ThingsSmartListIcon.titleFor(widget.type),
            style: ThingsTypography.largeTitle(palette.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThingsPalette palette,
    String scopeKey,
    String? selectedTagId,
  ) {
    final type = widget.type;
    if (type == SmartListType.trash) {
      return _buildTrashBody(context, palette);
    }
    if (type == SmartListType.today) {
      return _buildTodayBody(context, palette, scopeKey, selectedTagId);
    }
    if (type == SmartListType.logbook) {
      return _buildLogbookBody(context, palette, scopeKey, selectedTagId);
    }

    final rawList = switch (type) {
      SmartListType.inbox => ref.watch(inboxTodosProvider),
      SmartListType.anytime => ref.watch(anytimeTodosProvider),
      SmartListType.someday => ref.watch(somedayTodosProvider),
      _ => const <TodoWithDetails>[],
    };

    final usedTags = _collectUsedTags(rawList);
    final filtered = _applyTagFilter(rawList, selectedTagId);
    final isDraggingMagic = ref.watch(magicPlusDraggingProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(palette),
        TagFilterBar(scopeKey: scopeKey, availableTags: usedTags),
        Expanded(
          child: DragEdgeAutoScroller(
            controller: _scrollController,
            child: PullToQuickFindWrapper(
              child: filtered.isEmpty
                  ? ListView(
                      controller: _scrollController,
                      physics: PullToQuickFindWrapper.physics,
                      children: [
                        MagicPlusDropSlot(
                          isExpandedEmptyZone: true,
                          onDrop: () => _createTodoForList(),
                        ),
                        const SizedBox(height: 110),
                        _EmptyState(
                          type: type,
                          palette: palette,
                          hasTagFilter: selectedTagId != null,
                        ),
                      ],
                    )
                  : isDraggingMagic
                      ? ListView(
                          controller: _scrollController,
                          physics: PullToQuickFindWrapper.physics,
                          padding: const EdgeInsets.only(bottom: 100),
                          children: [
                            MagicPlusDropSlot(
                              onDrop: () => _createTodoForList(
                                customSortOrder: SortOrderUtils.between(
                                  null,
                                  filtered.first.todo.sortOrder,
                                ),
                              ),
                            ),
                            for (int i = 0; i < filtered.length; i++) ...[
                              TodoRow(
                                key: ValueKey(filtered[i].todo.id),
                                item: filtered[i],
                                showContextLabel: type != SmartListType.inbox,
                                showScheduleBadge:
                                    type == SmartListType.anytime,
                              ),
                              MagicPlusDropSlot(
                                onDrop: () => _createTodoForList(
                                  customSortOrder: SortOrderUtils.between(
                                    filtered[i].todo.sortOrder,
                                    i + 1 < filtered.length
                                        ? filtered[i + 1].todo.sortOrder
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        )
                      : ReorderableListView.builder(
                          scrollController: _scrollController,
                          physics: PullToQuickFindWrapper.physics,
                          padding: const EdgeInsets.only(bottom: 100),
                          buildDefaultDragHandles: false,
                          itemCount: filtered.length,
                          onReorderItem: (oldIdx, newIdx) {
                            ref
                                .read(todoActionsProvider)
                                .reorderTodos(filtered, oldIdx, newIdx);
                          },
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            return ReorderableDelayedDragStartListener(
                              key: ValueKey(item.todo.id),
                              index: index,
                              child: TodoRow(
                                item: item,
                                showContextLabel: type != SmartListType.inbox,
                                showScheduleBadge:
                                    type == SmartListType.anytime,
                              ),
                            );
                          },
                        ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTodayBody(
    BuildContext context,
    ThingsPalette palette,
    String scopeKey,
    String? selectedTagId,
  ) {
    final today = ref.watch(currentDayProvider);
    final allToday = ref.watch(todayTodosProvider);
    final usedTags = _collectUsedTags(allToday);
    final daytime =
        _applyTagFilter(ref.watch(todayDaytimeTodosProvider), selectedTagId);
    final evening =
        _applyTagFilter(ref.watch(todayEveningTodosProvider), selectedTagId);

    final isEmpty = daytime.isEmpty && evening.isEmpty;
    final isDraggingMagic = ref.watch(magicPlusDraggingProvider);
    final isDraggingTodo = ref.watch(draggingTodoIdProvider) != null;
    final isAnyDrag = isDraggingMagic || isDraggingTodo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(palette),
        TagFilterBar(scopeKey: scopeKey, availableTags: usedTags),
        Expanded(
          child: DragEdgeAutoScroller(
            controller: _scrollController,
            child: PullToQuickFindWrapper(
              child: ListView(
                controller: _scrollController,
                physics: PullToQuickFindWrapper.physics,
                padding: const EdgeInsets.only(bottom: 100),
                children: [
                  // Read-only Android system calendar events for Today
                  CalendarDayEventsBox(
                    day: today,
                    showPermissionPrompt: true,
                  ),

                  if (isEmpty && !isAnyDrag) ...[
                    const SizedBox(height: 110),
                    _EmptyState(
                      type: SmartListType.today,
                      palette: palette,
                      hasTagFilter: selectedTagId != null,
                    ),
                  ] else ...[
                    // Daytime drop slot at top
                    UnifiedDropSlot(
                      isExpandedEmptyZone: daytime.isEmpty,
                      magicLabel: '松手安排在今天',
                      todoMoveLabel: '松手移到「今天」',
                      onMagicDrop: () => _createTodoForList(
                        customSortOrder: daytime.isNotEmpty
                            ? SortOrderUtils.between(
                                null,
                                daytime.first.todo.sortOrder,
                              )
                            : null,
                      ),
                      onTodoDrop: (todoId) {
                        final targetOrder = daytime.isNotEmpty
                            ? SortOrderUtils.between(
                                null,
                                daytime.first.todo.sortOrder,
                              )
                            : SortOrderUtils.step;
                        ref.read(todoActionsProvider).moveTodoWithinToday(
                              todoId,
                              isEvening: false,
                              newSortOrder: targetOrder,
                            );
                      },
                    ),

                    for (int i = 0; i < daytime.length; i++) ...[
                      DraggableTodoCard(
                        key: ValueKey('drag_${daytime[i].todo.id}'),
                        item: daytime[i],
                        child: TodoRow(
                          key: ValueKey(daytime[i].todo.id),
                          item: daytime[i],
                          showContextLabel: true,
                        ),
                      ),
                      UnifiedDropSlot(
                        magicLabel: '松手插入到此处',
                        todoMoveLabel: '松手移到此处',
                        onMagicDrop: () => _createTodoForList(
                          customSortOrder: SortOrderUtils.between(
                            daytime[i].todo.sortOrder,
                            i + 1 < daytime.length
                                ? daytime[i + 1].todo.sortOrder
                                : null,
                          ),
                        ),
                        onTodoDrop: (todoId) {
                          if (todoId == daytime[i].todo.id) return;
                          final order = SortOrderUtils.between(
                            daytime[i].todo.sortOrder,
                            i + 1 < daytime.length
                                ? daytime[i + 1].todo.sortOrder
                                : null,
                          );
                          ref.read(todoActionsProvider).moveTodoWithinToday(
                                todoId,
                                isEvening: false,
                                newSortOrder: order,
                              );
                        },
                      ),
                    ],

                    // This Evening section (also appears automatically while dragging!)
                    if (evening.isNotEmpty || isAnyDrag) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 22, 18, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  CupertinoIcons.moon_fill,
                                  size: 16,
                                  color: ThingsColors.eveningIndigo,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  '今晚',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Divider(height: 0.7, color: palette.divider),
                          ],
                        ),
                      ),
                      UnifiedDropSlot(
                        isExpandedEmptyZone: evening.isEmpty,
                        magicLabel: '松手安排在今晚',
                        todoMoveLabel: '松手移到「今晚」',
                        onMagicDrop: () => _createTodoForList(
                          isEvening: true,
                          customSortOrder: evening.isNotEmpty
                              ? SortOrderUtils.between(
                                  null,
                                  evening.first.todo.sortOrder,
                                )
                              : null,
                        ),
                        onTodoDrop: (todoId) {
                          final order = evening.isNotEmpty
                              ? SortOrderUtils.between(
                                  null,
                                  evening.first.todo.sortOrder,
                                )
                              : SortOrderUtils.step;
                          ref.read(todoActionsProvider).moveTodoWithinToday(
                                todoId,
                                isEvening: true,
                                newSortOrder: order,
                              );
                        },
                      ),
                      for (int i = 0; i < evening.length; i++) ...[
                        DraggableTodoCard(
                          key: ValueKey('drag_eve_${evening[i].todo.id}'),
                          item: evening[i],
                          child: TodoRow(
                            key: ValueKey(evening[i].todo.id),
                            item: evening[i],
                            showContextLabel: true,
                          ),
                        ),
                        UnifiedDropSlot(
                          magicLabel: '松手插入到今晚',
                          todoMoveLabel: '松手移到今晚此处',
                          onMagicDrop: () => _createTodoForList(
                            isEvening: true,
                            customSortOrder: SortOrderUtils.between(
                              evening[i].todo.sortOrder,
                              i + 1 < evening.length
                                  ? evening[i + 1].todo.sortOrder
                                  : null,
                            ),
                          ),
                          onTodoDrop: (todoId) {
                            if (todoId == evening[i].todo.id) return;
                            final order = SortOrderUtils.between(
                              evening[i].todo.sortOrder,
                              i + 1 < evening.length
                                  ? evening[i + 1].todo.sortOrder
                                  : null,
                            );
                            ref.read(todoActionsProvider).moveTodoWithinToday(
                                  todoId,
                                  isEvening: true,
                                  newSortOrder: order,
                                );
                          },
                        ),
                      ],
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLogbookBody(
    BuildContext context,
    ThingsPalette palette,
    String scopeKey,
    String? selectedTagId,
  ) {
    final allLogged = ref.watch(logbookTodosProvider);
    final usedTags = _collectUsedTags(allLogged);
    final filtered = _applyTagFilter(allLogged, selectedTagId);

    final grouped = <String, List<TodoWithDetails>>{};
    for (final item in filtered) {
      final dt = item.todo.completedAt ?? item.todo.updatedAt;
      final key = ThingsDateUtils.formatMonthHeader(dt);
      (grouped[key] ??= []).add(item);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(palette),
        TagFilterBar(scopeKey: scopeKey, availableTags: usedTags),
        Expanded(
          child: PullToQuickFindWrapper(
            child: filtered.isEmpty
                ? ListView(
                    physics: PullToQuickFindWrapper.physics,
                    children: [
                      const SizedBox(height: 120),
                      _EmptyState(
                        type: SmartListType.logbook,
                        palette: palette,
                        hasTagFilter: selectedTagId != null,
                      ),
                    ],
                  )
                : ListView(
                    physics: PullToQuickFindWrapper.physics,
                    padding: const EdgeInsets.only(bottom: 48),
                    children: [
                      for (final entry in grouped.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                          child: Text(
                            entry.key,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        for (final item in entry.value)
                          TodoRow(
                            key: ValueKey(item.todo.id),
                            item: item,
                            showContextLabel: true,
                            showCompletedDate: true,
                          ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildTrashBody(
    BuildContext context,
    ThingsPalette palette,
  ) {
    final trashedTodos = ref.watch(trashedTodosStreamProvider).value ?? const [];
    final trashedProjects =
        ref.watch(trashedProjectsStreamProvider).value ?? const [];
    final isEmpty = trashedTodos.isEmpty && trashedProjects.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(palette),
        Expanded(
          child: isEmpty
              ? _EmptyState(
                  type: SmartListType.trash,
                  palette: palette,
                  hasTagFilter: false,
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 48),
                  children: [
                    for (final p in trashedProjects)
                      ListTile(
                        leading: const ProjectPieChart(progress: 0, size: 19),
                        title: Text(p.title),
                        subtitle: const Text('已删除项目'),
                        trailing: TextButton(
                          onPressed: () => ref
                              .read(todoActionsProvider)
                              .restoreProject(p.id),
                          child: const Text('放回原处'),
                        ),
                      ),
                    for (final t in trashedTodos)
                      ListTile(
                        leading: ThingsCheckbox(
                          isCompleted: t.status == ItemStatus.completed,
                          isCanceled: t.status == ItemStatus.canceled,
                        ),
                        title: Text(
                          t.title.isEmpty ? '无标题待办' : t.title,
                          style: TextStyle(color: palette.textSecondary),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () => ref
                                  .read(todoActionsProvider)
                                  .restoreTodo(t.id),
                              child: const Text('恢复'),
                            ),
                            IconButton(
                              icon: Icon(
                                CupertinoIcons.delete,
                                size: 18,
                                color: palette.textMuted,
                              ),
                              onPressed: () => ref
                                  .read(todoActionsProvider)
                                  .permanentlyDeleteTodo(t.id),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final SmartListType type;
  final ThingsPalette palette;
  final bool hasTagFilter;

  const _EmptyState({
    required this.type,
    required this.palette,
    required this.hasTagFilter,
  });

  @override
  Widget build(BuildContext context) {
    final message = hasTagFilter
        ? '当前标签下没有待办'
        : switch (type) {
            SmartListType.inbox => '收件箱已清空',
            SmartListType.today => '今天还没有安排任务',
            SmartListType.anytime => '暂无随时可做的待办',
            SmartListType.someday => '暂无搁置到某天的想法',
            SmartListType.logbook => '已完成的待办会记录在这里',
            SmartListType.trash => '废纸篓是空的',
            SmartListType.upcoming => '暂无未来计划',
          };

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: 0.32,
            child: ThingsSmartListIcon(type: type, size: 52),
          ),
          const SizedBox(height: 14),
          Text(
            message,
            style: TextStyle(
              fontSize: 15,
              color: palette.textMuted,
            ),
          ),
          const SizedBox(height: 48),
        ],
      ),
    );
  }
}
