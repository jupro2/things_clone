import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/providers/vps_sync_providers.dart';

class VpsSyncScreen extends ConsumerStatefulWidget {
  const VpsSyncScreen({super.key});

  @override
  ConsumerState<VpsSyncScreen> createState() => _VpsSyncScreenState();
}

class _VpsSyncScreenState extends ConsumerState<VpsSyncScreen> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();
  bool _obscureToken = true;
  bool _initializedFields = false;

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  void _syncControllers(String url, String token) {
    if (_initializedFields) return;
    _urlController.text = url;
    _tokenController.text = token;
    _initializedFields = true;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _connectAndSync() async {
    FocusScope.of(context).unfocus();
    final ok = await ref.read(vpsSyncProvider.notifier).testAndConnect(
          serverUrl: _urlController.text,
          token: _tokenController.text,
        );
    if (ok) {
      _showSnack('VPS 连接成功并已完成双向增量同步');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final syncState = ref.watch(vpsSyncProvider);
    final cfg = syncState.config;
    _syncControllers(cfg.serverUrl, cfg.token);

    final busy = syncState.isTesting || syncState.isSyncing;
    final lastSyncStr = cfg.lastSyncAt != null
        ? DateFormat('yyyy-MM-dd HH:mm:ss').format(cfg.lastSyncAt!)
        : '尚未同步';

    return Scaffold(
      backgroundColor: palette.homeBg,
      appBar: AppBar(
        backgroundColor: palette.homeBg,
        title: const Text('自建 VPS 同步'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 40),
        children: [
          // Status Hero Card
          _Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: (syncState.isConnected
                                  ? ThingsColors.logbookGreen
                                  : ThingsColors.primaryBlue)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          syncState.isConnected
                              ? CupertinoIcons.cloud_upload_fill
                              : CupertinoIcons.desktopcomputer,
                          color: syncState.isConnected
                              ? ThingsColors.logbookGreen
                              : ThingsColors.primaryBlue,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              syncState.isConnected
                                  ? '已连接私有 VPS 同步服务'
                                  : '连接你的私有 VPS（100% 无损）',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: palette.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              syncState.isConnected
                                  ? '同步游标 #${cfg.lastServerSeq} · 上次：$lastSyncStr'
                                  : '保留全部领域、项目、标题分组、今晚、子清单与标签',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (syncState.lastSummary != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: ThingsColors.logbookGreen.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        syncState.lastSummary!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: ThingsColors.logbookGreen,
                        ),
                      ),
                    ),
                  ],
                  if (syncState.lastError != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: ThingsColors.deadlineRed.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        syncState.lastError!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: ThingsColors.deadlineRed,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),
          _SectionLabel('VPS 服务配置', palette),
          _Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '服务地址（支持 http://IP:端口 或 https://域名）',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _urlController,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: InputDecoration(
                      hintText: '例如：http://38.47.126.64:8787',
                      isDense: true,
                      filled: true,
                      fillColor: palette.pillBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '同步密钥（THINGS_SYNC_TOKEN）',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _tokenController,
                    obscureText: _obscureToken,
                    autocorrect: false,
                    decoration: InputDecoration(
                      hintText: '粘贴 VPS .env 中的同步 Token',
                      isDense: true,
                      filled: true,
                      fillColor: palette.pillBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: _obscureToken ? '显示密钥' : '隐藏密钥',
                            icon: Icon(
                              _obscureToken
                                  ? CupertinoIcons.eye
                                  : CupertinoIcons.eye_slash,
                              size: 18,
                              color: palette.textSecondary,
                            ),
                            onPressed: () =>
                                setState(() => _obscureToken = !_obscureToken),
                          ),
                          IconButton(
                            tooltip: '从剪贴板粘贴',
                            icon: Icon(
                              CupertinoIcons.doc_on_clipboard,
                              size: 18,
                              color: palette.textSecondary,
                            ),
                            onPressed: () async {
                              final data =
                                  await Clipboard.getData('text/plain');
                              if (data?.text != null &&
                                  data!.text!.trim().isNotEmpty) {
                                _tokenController.text = data.text!.trim();
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: ThingsColors.primaryBlue,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              CupertinoIcons.arrow_2_circlepath,
                              size: 18,
                            ),
                      label: Text(
                        syncState.isTesting
                            ? '正在验证连接...'
                            : (syncState.isSyncing
                                ? '正在双向增量同步...'
                                : (syncState.isConnected
                                    ? '保存并立即同步'
                                    : '连接并首次同步')),
                      ),
                      onPressed: busy ? null : _connectAndSync,
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (syncState.isConnected) ...[
            const SizedBox(height: 18),
            _SectionLabel('同步选项', palette),
            _Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const Icon(
                      CupertinoIcons.bolt_fill,
                      color: ThingsColors.primaryBlue,
                    ),
                    title: const Text('改动自动实时同步'),
                    subtitle: const Text('新增、编辑、勾选或切回前台时自动增量同步'),
                    value: cfg.autoSync,
                    onChanged: (v) =>
                        ref.read(vpsSyncProvider.notifier).setAutoSync(v),
                  ),
                  Divider(height: 0.7, color: palette.divider),
                  ListTile(
                    enabled: !busy,
                    leading: const Icon(
                      CupertinoIcons.arrow_counterclockwise,
                      color: ThingsColors.anytimeTeal,
                    ),
                    title: const Text('全量重新对齐同步'),
                    subtitle: const Text('重置同步游标并从头双向合并全部数据'),
                    onTap: () async {
                      final ok = await ref
                          .read(vpsSyncProvider.notifier)
                          .forceFullResync();
                      if (ok) _showSnack('全量重新同步完成');
                    },
                  ),
                  Divider(height: 0.7, color: palette.divider),
                  ListTile(
                    enabled: !busy,
                    leading: const Icon(
                      CupertinoIcons.link_circle,
                      color: ThingsColors.deadlineRed,
                    ),
                    title: const Text(
                      '断开 VPS 连接',
                      style: TextStyle(color: ThingsColors.deadlineRed),
                    ),
                    subtitle: const Text('仅清除本机同步配置，不删除本地或云端数据'),
                    onTap: () async {
                      await ref.read(vpsSyncProvider.notifier).disconnect();
                      _tokenController.clear();
                      _showSnack('已断开 VPS 同步');
                    },
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),
          _SectionLabel('Omarchy / 桌面端对接信息', palette),
          _Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '你的 Omarchy 桌面端可直接调用同一套开放 REST 增量同步接口，与本机 Android 实现无损多端互通：',
                    style: TextStyle(
                      fontSize: 13,
                      color: palette.textSecondary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _MonoLine(
                    label: '双向增量同步',
                    value: 'POST ${cfg.normalizedBaseUrl.isEmpty ? "http://<VPS_IP>:8787" : cfg.normalizedBaseUrl}/api/v1/sync',
                    palette: palette,
                  ),
                  const SizedBox(height: 6),
                  _MonoLine(
                    label: '实时推送 (SSE)',
                    value: 'GET  ${cfg.normalizedBaseUrl.isEmpty ? "http://<VPS_IP>:8787" : cfg.normalizedBaseUrl}/api/v1/events',
                    palette: palette,
                  ),
                  const SizedBox(height: 6),
                  _MonoLine(
                    label: '全量快照查看',
                    value: 'GET  ${cfg.normalizedBaseUrl.isEmpty ? "http://<VPS_IP>:8787" : cfg.normalizedBaseUrl}/api/v1/snapshot',
                    palette: palette,
                  ),
                  if (cfg.deviceId.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      '当前设备 ID：${cfg.deviceId}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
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

class _Card extends StatelessWidget {
  final Widget child;

  const _Card({required this.child});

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
        child: child,
      ),
    );
  }
}

class _MonoLine extends StatelessWidget {
  final String label;
  final String value;
  final ThingsPalette palette;

  const _MonoLine({
    required this.label,
    required this.value,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: palette.pillBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: palette.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            value,
            style: TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
              color: palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
