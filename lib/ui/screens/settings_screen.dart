import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/providers/actions_provider.dart';
import 'package:things_clone/providers/database_provider.dart';
import 'package:things_clone/providers/ticktick_providers.dart';
import 'package:things_clone/providers/todo_providers.dart';
import 'package:things_clone/providers/ui_state_providers.dart';
import 'package:things_clone/ui/screens/ticktick_sync_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _exportJsonBackup() async {
    setState(() => _busy = true);
    try {
      final jsonStr =
          await ref.read(backupServiceProvider).exportToJsonString();
      final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName = 'things_backup_$stamp.json';

      String? savedLocation;
      try {
        final uri = await FilePicker.saveFile(
          dialogTitle: '保存 Things 本地备份',
          fileName: fileName,
          mimeType: 'application/json',
          bytes: Uint8List.fromList(utf8.encode(jsonStr)),
        );
        if (uri != null) {
          savedLocation = uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
        }
      } catch (_) {
        // Fallback to app documents directory
        final dir = await getApplicationDocumentsDirectory();
        final file = File(p.join(dir.path, fileName));
        await file.writeAsString(jsonStr);
        savedLocation = file.path;
      }

      if (savedLocation != null && savedLocation.isNotEmpty) {
        _showSnack('备份已保存：$savedLocation');
      }
    } catch (e) {
      _showSnack('导出失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyJsonBackupToClipboard() async {
    setState(() => _busy = true);
    try {
      final jsonStr =
          await ref.read(backupServiceProvider).exportToJsonString();
      await Clipboard.setData(ClipboardData(text: jsonStr));
      _showSnack('已复制完整 JSON 备份到剪贴板');
    } catch (e) {
      _showSnack('复制失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importJsonBackup() async {
    setState(() => _busy = true);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (files.isEmpty) return;

      final picked = files.first;
      final bytes = await picked.readAsBytes();
      final rawJson = utf8.decode(bytes);

      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('恢复本地备份？'),
          content: const Text('恢复备份将替换当前设备上的所有本地数据，是否继续？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: ThingsColors.primaryBlue,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('确认恢复'),
            ),
          ],
        ),
      );

      if (confirmed != true) return;
      final stats = await ref
          .read(backupServiceProvider)
          .importFromJsonString(rawJson, replaceExisting: true);
      _showSnack(
        '恢复成功：${stats.areas} 个领域，${stats.projects} 个项目，${stats.todos} 条待办',
      );
    } catch (e) {
      _showSnack('导入失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openTagManager() async {
    final controller = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final tags = ref.watch(tagsStreamProvider).value ?? const [];
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 18,
                  right: 18,
                  top: 14,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 18,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '管理标签',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: controller,
                            decoration: const InputDecoration(
                              hintText: '新标签名称',
                              isDense: true,
                            ),
                            onSubmitted: (v) async {
                              if (v.trim().isNotEmpty) {
                                await ref
                                    .read(todoActionsProvider)
                                    .createTag(v.trim());
                                controller.clear();
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () async {
                            final v = controller.text.trim();
                            if (v.isNotEmpty) {
                              await ref.read(todoActionsProvider).createTag(v);
                              controller.clear();
                            }
                          },
                          child: const Text('添加'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (tags.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Center(child: Text('暂无标签')),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: tags.length,
                          itemBuilder: (_, idx) {
                            final tag = tags[idx];
                            return ListTile(
                              dense: true,
                              leading: const Icon(CupertinoIcons.tag, size: 18),
                              title: Text(tag.name),
                              trailing: IconButton(
                                icon: const Icon(
                                  CupertinoIcons.trash,
                                  size: 18,
                                  color: ThingsColors.deadlineRed,
                                ),
                                onPressed: () => ref
                                    .read(todoActionsProvider)
                                    .deleteTag(tag.id),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      backgroundColor: palette.homeBg,
      appBar: AppBar(
        backgroundColor: palette.homeBg,
        title: const Text('设置'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 40),
        children: [
          _SectionTitle('外观', palette),
          _SettingsCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                  width: double.infinity,
                  child: CupertinoSlidingSegmentedControl<ThemeMode>(
                    backgroundColor: palette.pillBg,
                    thumbColor: palette.cardBg,
                    groupValue: themeMode,
                    children: const {
                      ThemeMode.light: Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Text(
                          '浅色',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      ThemeMode.dark: Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Text(
                          '深色',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      ThemeMode.system: Padding(
                        padding: EdgeInsets.symmetric(vertical: 7),
                        child: Text(
                          '跟随系统',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    },
                    onValueChanged: (m) {
                      if (m != null) {
                        ref.read(themeModeProvider.notifier).setMode(m);
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          _SectionTitle('云同步（TickTick 国际版）', palette),
          _SettingsCard(
            children: [
              Consumer(
                builder: (context, ref, _) {
                  final syncState = ref.watch(tickTickSyncProvider);
                  return ListTile(
                    leading: Icon(
                      CupertinoIcons.arrow_2_circlepath_circle_fill,
                      color: syncState.isConnected
                          ? ThingsColors.logbookGreen
                          : ThingsColors.primaryBlue,
                      size: 24,
                    ),
                    title: const Text('TickTick 国际版双向同步'),
                    subtitle: Text(
                      syncState.isConnected
                          ? (syncState.isSyncing
                              ? '正在同步...'
                              : (syncState.lastSummary ?? '已连接 ticktick.com'))
                          : '连接账号以多端同步清单与待办',
                    ),
                    trailing: const Icon(CupertinoIcons.chevron_right, size: 17),
                    onTap: () {
                      Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) => const TickTickSyncScreen(),
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 18),

          _SectionTitle('日历与整理', palette),
          _SettingsCard(
            children: [
              SwitchListTile(
                secondary: const Icon(
                  CupertinoIcons.calendar,
                  color: ThingsColors.upcomingRed,
                ),
                title: const Text('显示系统日历日程'),
                subtitle: const Text('在「今天」和「计划」顶部只读展示本地日程'),
                value: ref.watch(showCalendarEventsProvider),
                onChanged: (v) async {
                  await ref
                      .read(showCalendarEventsProvider.notifier)
                      .setEnabled(v);
                  if (v) {
                    await ref.read(calendarServiceProvider).requestPermission();
                    ref.read(calendarRefreshTickProvider.notifier).bump();
                  }
                },
              ),
              Divider(height: 0.7, color: palette.divider),
              ListTile(
                leading: const Icon(
                  CupertinoIcons.tag,
                  color: ThingsColors.primaryBlue,
                ),
                title: const Text('管理标签'),
                trailing: const Icon(CupertinoIcons.chevron_right, size: 17),
                onTap: _openTagManager,
              ),
            ],
          ),
          const SizedBox(height: 18),

          _SectionTitle('本地数据备份（JSON）', palette),
          _SettingsCard(
            children: [
              ListTile(
                enabled: !_busy,
                leading: const Icon(
                  CupertinoIcons.arrow_down_doc,
                  color: ThingsColors.logbookGreen,
                ),
                title: const Text('导出 JSON 备份文件'),
                subtitle: const Text('保存所有领域、项目、待办、子清单与标签'),
                onTap: _exportJsonBackup,
              ),
              Divider(height: 0.7, color: palette.divider),
              ListTile(
                enabled: !_busy,
                leading: const Icon(
                  CupertinoIcons.doc_on_clipboard,
                  color: ThingsColors.anytimeTeal,
                ),
                title: const Text('复制 JSON 备份到剪贴板'),
                onTap: _copyJsonBackupToClipboard,
              ),
              Divider(height: 0.7, color: palette.divider),
              ListTile(
                enabled: !_busy,
                leading: const Icon(
                  CupertinoIcons.arrow_up_doc,
                  color: ThingsColors.primaryBlue,
                ),
                title: const Text('从 JSON 备份恢复'),
                subtitle: const Text('选择之前导出的 .json 文件'),
                onTap: _importJsonBackup,
              ),
            ],
          ),
          const SizedBox(height: 18),

          _SectionTitle('数据维护', palette),
          _SettingsCard(
            children: [
              ListTile(
                leading: const Icon(
                  CupertinoIcons.sparkles,
                  color: ThingsColors.todayYellow,
                ),
                title: const Text('重新注入示例数据'),
                subtitle: const Text('添加一组 Things 3 风格的新手示例任务'),
                onTap: () async {
                  await ref.read(seedServiceProvider).seedSampleData();
                  _showSnack('已添加示例数据');
                },
              ),
              Divider(height: 0.7, color: palette.divider),
              ListTile(
                leading: const Icon(
                  CupertinoIcons.trash,
                  color: ThingsColors.deadlineRed,
                ),
                title: const Text(
                  '清空全部本地数据',
                  style: TextStyle(color: ThingsColors.deadlineRed),
                ),
                onTap: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('清空全部本地数据？'),
                      content: const Text('建议先导出 JSON 备份。此操作不可撤销。'),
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
                          child: const Text('全部清空'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    await ref.read(appDatabaseProvider).clearAllData();
                    _showSnack('已清空全部本地数据');
                  }
                },
              ),
            ],
          ),

          const SizedBox(height: 26),
          Center(
            child: Text(
              'Things Local · 纯本地 SQLite 存储（已预留 UUID 同步字段）',
              style: TextStyle(fontSize: 12, color: palette.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  final ThingsPalette palette;

  const _SectionTitle(this.text, this.palette);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final List<Widget> children;

  const _SettingsCard({required this.children});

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
      child: Column(children: children),
    );
  }
}
