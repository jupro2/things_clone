import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/core/utils/sort_order.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/screens/project_screen.dart';
import 'package:things_clone/ui/widgets/create_list_sheet.dart';
import 'package:things_clone/ui/widgets/magic_plus_button.dart';
import 'package:things_clone/ui/widgets/pull_to_quick_find.dart';
import 'package:things_clone/ui/widgets/quick_add_fab.dart';
import 'package:things_clone/ui/widgets/quick_entry_todo_modal.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';
import 'package:things_clone/ui/widgets/todo_row.dart';

/// Authentic Things 3 Area Detail Screen (shows nested Projects + direct Area To-Dos).
class AreaScreen extends ConsumerWidget {
  final String areaId;

  const AreaScreen({super.key, required this.areaId});

  Future<void> _renameArea(
    BuildContext context,
    WidgetRef ref,
    Area area,
  ) async {
    final controller = TextEditingController(text: area.title);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名领域'),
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
    if (res != null && res.trim().isNotEmpty) {
      await ref.read(todoActionsProvider).renameArea(area.id, res.trim());
    }
  }

  Future<void> _addDirectTodo(WidgetRef ref, {double? customSortOrder}) async {
    final newId = await ref.read(todoActionsProvider).createTodo(
          areaId: areaId,
          scheduleType: ScheduleType.anytime,
          customSortOrder: customSortOrder,
        );
    ref.read(expandedTodoIdProvider.notifier).expand(newId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ThingsPalette.of(context);
    final areas = ref.watch(areasWithProjectsProvider);
    final awp = areas
        .where((a) => a.area.id == areaId)
        .cast<AreaWithProjects?>()
        .firstOrNull;

    if (awp == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('领域不存在')),
      );
    }

    final directTodos = ref.watch(areaDirectTodosProvider(areaId));
    final hasExpanded = ref.watch(expandedTodoIdProvider) != null;

    return PopScope(
      canPop: !hasExpanded,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        FocusScope.of(context).unfocus();
        ref.read(expandedTodoIdProvider.notifier).collapse();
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
            icon: const Icon(CupertinoIcons.back),
            onPressed: () {
              ref.read(expandedTodoIdProvider.notifier).collapse();
              Navigator.of(context).pop();
            },
          ),
          actions: [
            IconButton(
              tooltip: '在此领域新建项目',
              icon: const Icon(CupertinoIcons.folder_badge_plus, size: 22),
              onPressed: () =>
                  showCreateListSheet(context, preselectedAreaId: areaId),
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'rename') {
                  await _renameArea(context, ref, awp.area);
                } else if (v == 'delete') {
                  await ref.read(todoActionsProvider).deleteArea(awp.area.id);
                  if (context.mounted) Navigator.of(context).pop();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('重命名领域')),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    '删除领域',
                    style: TextStyle(color: ThingsColors.deadlineRed),
                  ),
                ),
              ],
            ),
          ],
        ),
        floatingActionButton: QuickAddFab(
          enableMagicDrag: true,
          tooltip: '新建领域待办',
          onPressed: () {
            ref.read(expandedTodoIdProvider.notifier).collapse();
            showQuickEntryTodoModal(
              context,
              initialSchedule: ScheduleType.anytime,
              initialAreaId: areaId,
              insertAtTop: false,
            );
          },
        ),
        body: PullToQuickFindWrapper(
          child: ListView(
            physics: PullToQuickFindWrapper.physics,
            padding: const EdgeInsets.only(bottom: 100),
          children: [
            // Area Title
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
              child: GestureDetector(
                onTap: () => _renameArea(context, ref, awp.area),
                child: Row(
                  children: [
                    const AreaBoxIcon(size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        awp.area.title,
                        style: ThingsTypography.largeTitle(palette.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Projects inside Area
            if (awp.projects.isNotEmpty) ...[
              for (final p in awp.projects)
                InkWell(
                  onTap: () {
                    ref.read(expandedTodoIdProvider.notifier).collapse();
                    Navigator.of(context).push(
                      CupertinoPageRoute(
                        builder: (_) => ProjectScreen(projectId: p.project.id),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        ProjectPieChart(
                          progress: p.progress,
                          size: 21,
                          isSomeday:
                              p.project.scheduleType == ScheduleType.someday,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            p.project.title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                        if (p.activeTodoCount > 0)
                          Text(
                            '${p.activeTodoCount}',
                            style: TextStyle(
                              fontSize: 14,
                              color: palette.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                child: Divider(height: 0.7, color: palette.divider),
              ),
            ],

            // Direct To-Dos under this Area with Magic Plus drop slots
            MagicPlusDropSlot(
              isExpandedEmptyZone: directTodos.isEmpty,
              label: '松手在此领域新建待办',
              onDrop: () => _addDirectTodo(
                ref,
                customSortOrder: directTodos.isNotEmpty
                    ? SortOrderUtils.between(
                        null,
                        directTodos.first.todo.sortOrder,
                      )
                    : null,
              ),
            ),
            for (int i = 0; i < directTodos.length; i++) ...[
              TodoRow(
                key: ValueKey(directTodos[i].todo.id),
                item: directTodos[i],
                showContextLabel: false,
                showScheduleBadge: true,
              ),
              MagicPlusDropSlot(
                onDrop: () => _addDirectTodo(
                  ref,
                  customSortOrder: SortOrderUtils.between(
                    directTodos[i].todo.sortOrder,
                    i + 1 < directTodos.length
                        ? directTodos[i + 1].todo.sortOrder
                        : null,
                  ),
                ),
              ),
            ],

            if (awp.projects.isEmpty && directTodos.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Text(
                    '此领域暂无项目或待办',
                    style: TextStyle(color: palette.textMuted, fontSize: 14.5),
                  ),
                ),
              ),
          ],
        ),
        ),
      ),
      ),
    );
  }
}
