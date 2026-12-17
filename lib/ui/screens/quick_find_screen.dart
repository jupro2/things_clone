import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/screens/area_screen.dart';
import 'package:things_clone/ui/screens/project_screen.dart';
import 'package:things_clone/ui/screens/smart_list_screen.dart';
import 'package:things_clone/ui/screens/upcoming_screen.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';
import 'package:things_clone/ui/widgets/todo_row.dart';

/// Authentic Things 3 Quick Find (全局快速查找).
class QuickFindScreen extends ConsumerStatefulWidget {
  const QuickFindScreen({super.key});

  @override
  ConsumerState<QuickFindScreen> createState() => _QuickFindScreenState();
}

class _QuickFindScreenState extends ConsumerState<QuickFindScreen> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final q = _query.trim().toLowerCase();

    final projects = ref.watch(projectsWithStatsProvider);
    final areas = ref.watch(areasWithProjectsProvider);
    final allTodos = ref.watch(allTodosWithDetailsProvider);

    final matchedSmartLists = SmartListType.values.where((t) {
      if (q.isEmpty) return false;
      final title = ThingsSmartListIcon.titleFor(t).toLowerCase();
      return title.contains(q) || t.name.contains(q);
    }).toList();

    final matchedAreas = q.isEmpty
        ? const <AreaWithProjects>[]
        : areas.where((a) => a.area.title.toLowerCase().contains(q)).toList();

    final matchedProjects = q.isEmpty
        ? const <ProjectWithStats>[]
        : projects
            .where((p) =>
                p.project.title.toLowerCase().contains(q) ||
                p.project.notes.toLowerCase().contains(q))
            .toList();

    final matchedTodos = q.isEmpty
        ? const <TodoWithDetails>[]
        : allTodos
            .where((t) =>
                t.todo.title.toLowerCase().contains(q) ||
                t.todo.notes.toLowerCase().contains(q) ||
                t.tags.any((tag) => tag.name.toLowerCase().contains(q)) ||
                t.checklist.any((c) => c.title.toLowerCase().contains(q)))
            .toList();

    final hasResults = matchedSmartLists.isNotEmpty ||
        matchedAreas.isNotEmpty ||
        matchedProjects.isNotEmpty ||
        matchedTodos.isNotEmpty;

    return Scaffold(
      backgroundColor: palette.listBg,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 12,
        title: Row(
          children: [
            Expanded(
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: palette.searchBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    Icon(
                      CupertinoIcons.search,
                      size: 17,
                      color: palette.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        autofocus: true,
                        onChanged: (v) => setState(() => _query = v),
                        style: TextStyle(
                          fontSize: 15.5,
                          color: palette.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: '搜索待办、备注、子清单、项目或标签...',
                          hintStyle: TextStyle(
                            fontSize: 14.5,
                            color: palette.textMuted,
                          ),
                          isCollapsed: true,
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    if (_query.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          _controller.clear();
                          setState(() => _query = '');
                        },
                        child: Icon(
                          CupertinoIcons.clear_circled_solid,
                          size: 17,
                          color: palette.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                ref.read(expandedTodoIdProvider.notifier).collapse();
                Navigator.of(context).pop();
              },
              child: const Text('取消'),
            ),
          ],
        ),
      ),
      body: q.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    CupertinoIcons.search,
                    size: 46,
                    color: palette.textMuted.withValues(alpha: 0.4),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '输入关键词即时查找任意内容',
                    style: TextStyle(color: palette.textMuted, fontSize: 14.5),
                  ),
                ],
              ),
            )
          : !hasResults
              ? Center(
                  child: Text(
                    '未找到与「$_query」匹配的结果',
                    style: TextStyle(color: palette.textMuted, fontSize: 14.5),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 40),
                  children: [
                    for (final sl in matchedSmartLists)
                      ListTile(
                        leading: ThingsSmartListIcon(type: sl),
                        title: Text(ThingsSmartListIcon.titleFor(sl)),
                        onTap: () {
                          Navigator.of(context).pushReplacement(
                            CupertinoPageRoute(
                              builder: (_) => sl == SmartListType.upcoming
                                  ? const UpcomingScreen()
                                  : SmartListScreen(type: sl),
                            ),
                          );
                        },
                      ),
                    for (final a in matchedAreas)
                      ListTile(
                        leading: const AreaBoxIcon(),
                        title: Text(a.area.title),
                        subtitle: const Text('领域'),
                        onTap: () {
                          Navigator.of(context).pushReplacement(
                            CupertinoPageRoute(
                              builder: (_) => AreaScreen(areaId: a.area.id),
                            ),
                          );
                        },
                      ),
                    for (final p in matchedProjects)
                      ListTile(
                        leading:
                            ProjectPieChart(progress: p.progress, size: 20),
                        title: Text(p.project.title),
                        subtitle: p.area != null ? Text(p.area!.title) : null,
                        onTap: () {
                          Navigator.of(context).pushReplacement(
                            CupertinoPageRoute(
                              builder: (_) =>
                                  ProjectScreen(projectId: p.project.id),
                            ),
                          );
                        },
                      ),
                    if (matchedTodos.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                        child: Text(
                          '待办事项 (${matchedTodos.length})',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                      for (final item in matchedTodos)
                        TodoRow(
                          key: ValueKey('qf_${item.todo.id}'),
                          item: item,
                          showContextLabel: true,
                          showScheduleBadge: true,
                        ),
                    ],
                  ],
                ),
    );
  }
}
