import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/data/database/app_database.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/ticktick_providers.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/providers/vps_sync_providers.dart';
import 'package:things_clone/ui/screens/area_screen.dart';
import 'package:things_clone/ui/screens/project_screen.dart';
import 'package:things_clone/ui/screens/settings_screen.dart';
import 'package:things_clone/ui/screens/smart_list_screen.dart';
import 'package:things_clone/ui/screens/upcoming_screen.dart';
import 'package:things_clone/ui/widgets/create_list_sheet.dart';
import 'package:things_clone/ui/widgets/pull_to_quick_find.dart';
import 'package:things_clone/ui/widgets/quick_add_fab.dart';
import 'package:things_clone/ui/widgets/quick_entry_todo_modal.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';

/// Authentic Things 3 Home Screen (iOS-style grouped overview).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _openSmartList(BuildContext context, WidgetRef ref, SmartListType type) {
    ref.read(expandedTodoIdProvider.notifier).collapse();
    if (type == SmartListType.upcoming) {
      Navigator.of(context).push(
        CupertinoPageRoute(builder: (_) => const UpcomingScreen()),
      );
      return;
    }
    Navigator.of(context).push(
      CupertinoPageRoute(builder: (_) => SmartListScreen(type: type)),
    );
  }

  void _openProject(BuildContext context, WidgetRef ref, String projectId) {
    ref.read(expandedTodoIdProvider.notifier).collapse();
    Navigator.of(context).push(
      CupertinoPageRoute(builder: (_) => ProjectScreen(projectId: projectId)),
    );
  }

  void _openArea(BuildContext context, WidgetRef ref, String areaId) {
    ref.read(expandedTodoIdProvider.notifier).collapse();
    Navigator.of(context).push(
      CupertinoPageRoute(builder: (_) => AreaScreen(areaId: areaId)),
    );
  }

  Future<void> _quickAddToInbox(BuildContext context, WidgetRef ref) async {
    ref.read(expandedTodoIdProvider.notifier).collapse();
    await showQuickEntryTodoModal(
      context,
      initialSchedule: ScheduleType.inbox,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ThingsPalette.of(context);
    final counts = ref.watch(smartListCountsProvider);
    final standaloneProjects = ref.watch(standaloneProjectsProvider);
    final areasWithProjects = ref.watch(areasWithProjectsProvider);
    final tickTickState = ref.watch(tickTickSyncProvider);
    final vpsState = ref.watch(vpsSyncProvider);
    final anySyncConnected = vpsState.isConnected || tickTickState.isConnected;
    final anySyncing = vpsState.isSyncing || tickTickState.isSyncing;

    return Scaffold(
      backgroundColor: palette.homeBg,
      floatingActionButton: QuickAddFab(
        tooltip: '快速新建到收件箱',
        onPressed: () => _quickAddToInbox(context, ref),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Top bar: Quick Find pill + Settings icon
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        Navigator.of(context).push(buildQuickFindRoute());
                      },
                      child: Container(
                        height: 38,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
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
                            Text(
                              '快速查找',
                              style: TextStyle(
                                fontSize: 15,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (anySyncConnected)
                    IconButton(
                      tooltip: anySyncing ? '同步中...' : '立即同步',
                      icon: anySyncing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ThingsColors.primaryBlue,
                              ),
                            )
                          : const Icon(
                              CupertinoIcons.arrow_2_circlepath,
                              size: 20,
                              color: ThingsColors.primaryBlue,
                            ),
                      onPressed: anySyncing
                          ? null
                          : () {
                              if (vpsState.isConnected) {
                                ref.read(vpsSyncProvider.notifier).syncNow();
                              }
                              if (tickTickState.isConnected) {
                                ref
                                    .read(tickTickSyncProvider.notifier)
                                    .syncNow();
                              }
                            },
                    ),
                  IconButton(
                    tooltip: '设置与备份',
                    icon: Icon(
                      CupertinoIcons.gear,
                      size: 22,
                      color: palette.textSecondary,
                    ),
                    onPressed: () {
                      Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) => const SettingsScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            // Main scrollable Home groups with Things 3 Pull-to-Quick-Find
            Expanded(
              child: PullToQuickFindWrapper(
                child: ListView(
                  physics: PullToQuickFindWrapper.physics,
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 96),
                children: [
                  // Group 1: Inbox
                  _ThingsCardGroup(
                    children: [
                      _HomeRow(
                        leading: const ThingsSmartListIcon(
                          type: SmartListType.inbox,
                        ),
                        title: '收件箱',
                        count: counts.inbox,
                        onTap: () =>
                            _openSmartList(context, ref, SmartListType.inbox),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Group 2: Today, Upcoming, Anytime, Someday
                  _ThingsCardGroup(
                    children: [
                      _HomeRow(
                        leading: const ThingsSmartListIcon(
                          type: SmartListType.today,
                        ),
                        title: '今天',
                        count: counts.today,
                        urgentCount: counts.todayOverdueDeadlines,
                        onTap: () =>
                            _openSmartList(context, ref, SmartListType.today),
                      ),
                      _HomeRow(
                        leading: const ThingsSmartListIcon(
                          type: SmartListType.upcoming,
                        ),
                        title: '计划',
                        count: counts.upcoming,
                        onTap: () => _openSmartList(
                            context, ref, SmartListType.upcoming),
                      ),
                      _HomeRow(
                        leading: const ThingsSmartListIcon(
                          type: SmartListType.anytime,
                        ),
                        title: '随时',
                        count: counts.anytime,
                        onTap: () =>
                            _openSmartList(context, ref, SmartListType.anytime),
                      ),
                      _HomeRow(
                        leading: const ThingsSmartListIcon(
                          type: SmartListType.someday,
                        ),
                        title: '某天',
                        count: counts.someday,
                        onTap: () =>
                            _openSmartList(context, ref, SmartListType.someday),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Group 3: Logbook & Trash
                  _ThingsCardGroup(
                    children: [
                      _HomeRow(
                        leading: const ThingsSmartListIcon(
                          type: SmartListType.logbook,
                        ),
                        title: '日志簿',
                        onTap: () =>
                            _openSmartList(context, ref, SmartListType.logbook),
                      ),
                      _HomeRow(
                        leading: const ThingsSmartListIcon(
                          type: SmartListType.trash,
                        ),
                        title: '废纸篓',
                        count: counts.trash,
                        onTap: () =>
                            _openSmartList(context, ref, SmartListType.trash),
                      ),
                    ],
                  ),

                  // Standalone Projects
                  if (standaloneProjects.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _ThingsCardGroup(
                      children: standaloneProjects.map((p) {
                        return _HomeRow(
                          leading: ProjectPieChart(
                            progress: p.progress,
                            size: 20,
                            isSomeday:
                                p.project.scheduleType == ScheduleType.someday,
                          ),
                          title: p.project.title,
                          count: p.activeTodoCount,
                          onTap: () => _openProject(context, ref, p.project.id),
                        );
                      }).toList(),
                    ),
                  ],

                  // Areas & their nested Projects
                  for (final awp in areasWithProjects) ...[
                    const SizedBox(height: 18),
                    _ThingsCardGroup(
                      children: [
                        _AreaHeaderRow(
                          awp: awp,
                          onOpenArea: () =>
                              _openArea(context, ref, awp.area.id),
                          onToggleCollapse: () => ref
                              .read(todoActionsProvider)
                              .toggleAreaCollapsed(awp.area),
                        ),
                        if (awp.projects.isNotEmpty)
                          _AnimatedAreaProjects(
                            isCollapsed: awp.area.isCollapsed,
                            projects: awp.projects,
                            onOpenProject: (id) =>
                                _openProject(context, ref, id),
                          ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 22),

                  // "+ 新建列表" button at bottom (signature Things 3)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: palette.textSecondary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text(
                        '新建列表',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      onPressed: () => showCreateListSheet(context),
                    ),
                  ),
                ],
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThingsCardGroup extends StatelessWidget {
  final List<Widget> children;

  const _ThingsCardGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: palette.cardBg,
        borderRadius: BorderRadius.circular(14),
        boxShadow: palette.homeGroupShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            for (int i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1)
                Padding(
                  padding: const EdgeInsets.only(left: 50),
                  child: Divider(height: 0.6, color: palette.divider),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HomeRow extends StatelessWidget {
  final Widget leading;
  final String title;
  final int count;
  final int urgentCount;
  final double leftPadding;
  final VoidCallback onTap;

  const _HomeRow({
    required this.leading,
    required this.title,
    this.count = 0,
    this.urgentCount = 0,
    this.leftPadding = 14,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(leftPadding, 11.5, 14, 11.5),
        child: Row(
          children: [
            SizedBox(width: 24, child: Center(child: leading)),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.1,
                  color: palette.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (urgentCount > 0)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: ThingsColors.deadlineRed,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$urgentCount',
                  style: ThingsTypography.numericBadge(
                    Colors.white,
                    size: 11.5,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            if (count > 0)
              Text(
                '$count',
                style: ThingsTypography.numericBadge(
                  palette.textSecondary,
                  size: 14,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AreaHeaderRow extends StatelessWidget {
  final AreaWithProjects awp;
  final VoidCallback onOpenArea;
  final VoidCallback onToggleCollapse;

  const _AreaHeaderRow({
    required this.awp,
    required this.onOpenArea,
    required this.onToggleCollapse,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return InkWell(
      onTap: onOpenArea,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(
          children: [
            const SizedBox(width: 24, child: Center(child: AreaBoxIcon())),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                awp.area.title,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: palette.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (awp.directActiveTodoCount > 0)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  '${awp.directActiveTodoCount}',
                  style: ThingsTypography.numericBadge(
                    palette.textMuted,
                    size: 13.5,
                  ),
                ),
              ),
            if (awp.projects.isNotEmpty)
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 28),
                icon: AnimatedRotation(
                  turns: awp.area.isCollapsed ? -0.25 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    CupertinoIcons.chevron_down,
                    size: 16,
                    color: palette.textMuted,
                  ),
                ),
                onPressed: onToggleCollapse,
              ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedAreaProjects extends StatelessWidget {
  final bool isCollapsed;
  final List<ProjectWithStats> projects;
  final ValueChanged<String> onOpenProject;

  const _AnimatedAreaProjects({
    required this.isCollapsed,
    required this.projects,
    required this.onOpenProject,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return AnimatedSize(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: isCollapsed
          ? const SizedBox.shrink()
          : Column(
              children: [
                for (int i = 0; i < projects.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 60),
                      child: Divider(height: 0.6, color: palette.divider),
                    ),
                  _HomeRow(
                    leading: ProjectPieChart(
                      progress: projects[i].progress,
                      size: 19,
                      isSomeday:
                          projects[i].project.scheduleType == ScheduleType.someday,
                    ),
                    title: projects[i].project.title,
                    count: projects[i].activeTodoCount,
                    leftPadding: 30,
                    onTap: () => onOpenProject(projects[i].project.id),
                  ),
                ],
              ],
            ),
    );
  }
}
