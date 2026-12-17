import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/data/models/view_models.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/ui/widgets/things_icons.dart';

class MovePickerResult {
  final String? projectId;
  final String? areaId;
  final String? headingId;
  final bool moveToInbox;

  const MovePickerResult({
    this.projectId,
    this.areaId,
    this.headingId,
    this.moveToInbox = false,
  });
}

Future<MovePickerResult?> showMovePickerSheet(
  BuildContext context, {
  String? currentProjectId,
  String? currentAreaId,
  String? currentHeadingId,
}) {
  return showModalBottomSheet<MovePickerResult>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _MovePickerSheet(
      currentProjectId: currentProjectId,
      currentAreaId: currentAreaId,
      currentHeadingId: currentHeadingId,
    ),
  );
}

class _MovePickerSheet extends ConsumerWidget {
  final String? currentProjectId;
  final String? currentAreaId;
  final String? currentHeadingId;

  const _MovePickerSheet({
    this.currentProjectId,
    this.currentAreaId,
    this.currentHeadingId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ThingsPalette.of(context);
    final standaloneProjects = ref.watch(standaloneProjectsProvider);
    final areasWithProjects = ref.watch(areasWithProjectsProvider);
    final allHeadings = ref.watch(headingsStreamProvider).value ?? const [];

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: palette.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Row(
                children: [
                  Text(
                    '移动到...',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  ListTile(
                    leading: const ThingsSmartListIcon(
                      type: SmartListType.inbox,
                    ),
                    title: const Text('收件箱'),
                    selected:
                        currentProjectId == null && currentAreaId == null,
                    onTap: () => Navigator.of(context).pop(
                      const MovePickerResult(moveToInbox: true),
                    ),
                  ),
                  if (standaloneProjects.isNotEmpty) ...[
                    _SectionLabel('独立项目', palette),
                    for (final p in standaloneProjects) ...[
                      _ProjectTile(
                        project: p,
                        selected: currentProjectId == p.project.id &&
                            currentHeadingId == null,
                        onTap: () => Navigator.of(context).pop(
                          MovePickerResult(projectId: p.project.id),
                        ),
                      ),
                      for (final h in allHeadings
                          .where((h) => h.projectId == p.project.id))
                        ListTile(
                          contentPadding:
                              const EdgeInsets.only(left: 52, right: 16),
                          dense: true,
                          leading: Icon(
                            CupertinoIcons.text_alignleft,
                            size: 15,
                            color: palette.headingBlue,
                          ),
                          title: Text(
                            h.title,
                            style: TextStyle(
                              color: palette.headingBlue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          selected: currentHeadingId == h.id,
                          onTap: () => Navigator.of(context).pop(
                            MovePickerResult(
                              projectId: p.project.id,
                              headingId: h.id,
                            ),
                          ),
                        ),
                    ],
                  ],
                  for (final awp in areasWithProjects) ...[
                    const Divider(height: 16),
                    ListTile(
                      leading: const AreaBoxIcon(),
                      title: Text(
                        awp.area.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      selected: currentAreaId == awp.area.id &&
                          currentProjectId == null,
                      onTap: () => Navigator.of(context).pop(
                        MovePickerResult(areaId: awp.area.id),
                      ),
                    ),
                    for (final p in awp.projects) ...[
                      _ProjectTile(
                        project: p,
                        indent: 32,
                        selected: currentProjectId == p.project.id &&
                            currentHeadingId == null,
                        onTap: () => Navigator.of(context).pop(
                          MovePickerResult(
                            projectId: p.project.id,
                            areaId: awp.area.id,
                          ),
                        ),
                      ),
                      for (final h in allHeadings
                          .where((h) => h.projectId == p.project.id))
                        ListTile(
                          contentPadding:
                              const EdgeInsets.only(left: 64, right: 16),
                          dense: true,
                          leading: Icon(
                            CupertinoIcons.text_alignleft,
                            size: 15,
                            color: palette.headingBlue,
                          ),
                          title: Text(
                            h.title,
                            style: TextStyle(
                              color: palette.headingBlue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          selected: currentHeadingId == h.id,
                          onTap: () => Navigator.of(context).pop(
                            MovePickerResult(
                              projectId: p.project.id,
                              areaId: awp.area.id,
                              headingId: h.id,
                            ),
                          ),
                        ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  final ThingsPalette palette;

  const _SectionLabel(this.text, this.palette);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary,
        ),
      ),
    );
  }
}

class _ProjectTile extends StatelessWidget {
  final ProjectWithStats project;
  final bool selected;
  final double indent;
  final VoidCallback onTap;

  const _ProjectTile({
    required this.project,
    required this.selected,
    this.indent = 16,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.only(left: indent, right: 16),
      leading: ProjectPieChart(progress: project.progress, size: 19),
      title: Text(project.project.title),
      selected: selected,
      onTap: onTap,
    );
  }
}
