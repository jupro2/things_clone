import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:things_clone/data/services/ticktick_api_client.dart';
import 'package:things_clone/providers/ticktick_providers.dart';
import 'package:url_launcher/url_launcher.dart';

class TickTickSyncScreen extends ConsumerStatefulWidget {
  const TickTickSyncScreen({super.key});

  @override
  ConsumerState<TickTickSyncScreen> createState() => _TickTickSyncScreenState();
}

class _TickTickSyncScreenState extends ConsumerState<TickTickSyncScreen> {
  final _clientIdController = TextEditingController();
  final _clientSecretController = TextEditingController();
  final _tokenController = TextEditingController();
  bool _showManualToken = false;
  bool _initialized = false;

  @override
  void dispose() {
    _clientIdController.dispose();
    _clientSecretController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  void _syncInitialControllers(String clientId, String clientSecret) {
    if (_initialized) return;
    _clientIdController.text = clientId;
    _clientSecretController.text = clientSecret;
    _initialized = true;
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

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    final syncState = ref.watch(tickTickSyncProvider);
    final cfg = syncState.config;
    _syncInitialControllers(cfg.clientId, cfg.clientSecret);

    final lastSyncLabel = cfg.lastSyncAt != null
        ? DateFormat('MM-dd HH:mm:ss').format(cfg.lastSyncAt!)
        : '尚未同步';

    return Scaffold(
      backgroundColor: palette.homeBg,
      appBar: AppBar(
        backgroundColor: palette.homeBg,
        title: const Text('TickTick 国际版同步'),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.back),
          onPressed: () {
            if (syncState.isAuthorizing) {
              ref.read(tickTickSyncProvider.notifier).cancelOAuth();
            }
            Navigator.of(context).pop();
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 48),
        children: [
          // Status & Immediate Sync Card
          _Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: syncState.isConnected
                              ? ThingsColors.logbookGreen
                              : palette.textMuted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        syncState.isConnected
                            ? '已连接 TickTick (ticktick.com)'
                            : '未连接 TickTick',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '上次同步：$lastSyncLabel',
                    style: ThingsTypography.caption(palette.textSecondary),
                  ),
                  if (syncState.lastSummary != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      syncState.lastSummary!,
                      style: ThingsTypography.caption(ThingsColors.logbookGreen),
                    ),
                  ],
                  if (syncState.lastError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      syncState.lastError!,
                      style: ThingsTypography.caption(ThingsColors.deadlineRed),
                    ),
                  ],
                  if (syncState.isConnected) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: ThingsColors.primaryBlue,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: syncState.isSyncing
                                ? null
                                : () async {
                                    final ok = await ref
                                        .read(tickTickSyncProvider.notifier)
                                        .syncNow();
                                    if (ok) {
                                      _showSnack('TickTick 双向同步完成');
                                    }
                                  },
                            icon: syncState.isSyncing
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
                                    size: 17,
                                  ),
                            label: Text(
                              syncState.isSyncing ? '同步中...' : '立即同步',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        TextButton(
                          onPressed: () async {
                            await ref
                                .read(tickTickSyncProvider.notifier)
                                .disconnect();
                            _showSnack('已断开 TickTick 同步（本地任务保留）');
                          },
                          child: const Text(
                            '断开',
                            style: TextStyle(color: ThingsColors.deadlineRed),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          if (syncState.isConnected) ...[
            const SizedBox(height: 14),
            _Card(
              child: SwitchListTile(
                secondary: const Icon(
                  CupertinoIcons.refresh_circled,
                  color: ThingsColors.primaryBlue,
                ),
                title: const Text('自动后台同步'),
                subtitle: const Text('启动应用或切回前台时自动拉取 TickTick 最新变更'),
                value: cfg.autoSync,
                onChanged: (v) =>
                    ref.read(tickTickSyncProvider.notifier).setAutoSync(v),
              ),
            ),
          ],

          const SizedBox(height: 18),
          _SectionLabel('一、在 TickTick 开发者后台获取密钥', palette),
          _Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '1. 打开 developer.ticktick.com/manage 新建一个个人应用。\n'
                    '2. 将 OAuth Redirect URL 填写为下方地址（点右侧按钮复制）：',
                    style: ThingsTypography.notes(palette.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: palette.pillBg,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            TickTickApiClient.redirectUri,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12.5,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(
                              const ClipboardData(
                                text: TickTickApiClient.redirectUri,
                              ),
                            );
                            _showSnack('已复制回调地址');
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              '复制',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: ThingsColors.primaryBlue,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(CupertinoIcons.globe, size: 15),
                      label: const Text('在浏览器打开 TickTick 开发者中心'),
                      onPressed: () {
                        launchUrl(
                          Uri.parse('https://developer.ticktick.com/manage'),
                          mode: LaunchMode.externalApplication,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),
          _SectionLabel('二、OAuth 2.0 授权登录', palette),
          _Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  TextField(
                    controller: _clientIdController,
                    decoration: InputDecoration(
                      labelText: 'Client ID',
                      filled: true,
                      fillColor: palette.pillBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _clientSecretController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'Client Secret',
                      filled: true,
                      fillColor: palette.pillBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: ThingsColors.primaryBlue,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      onPressed: syncState.isAuthorizing
                          ? null
                          : () async {
                              final cid = _clientIdController.text.trim();
                              final csec = _clientSecretController.text.trim();
                              if (cid.isEmpty || csec.isEmpty) {
                                _showSnack('请先填写 Client ID 和 Client Secret');
                                return;
                              }
                              final ok = await ref
                                  .read(tickTickSyncProvider.notifier)
                                  .authorizeWithOAuth(
                                    clientId: cid,
                                    clientSecret: csec,
                                  );
                              if (ok) {
                                _showSnack('TickTick 授权并同步成功！');
                              }
                            },
                      child: Text(
                        syncState.isAuthorizing
                            ? '等待浏览器授权回调...'
                            : (syncState.isConnected
                                ? '重新授权 TickTick'
                                : '前往 TickTick 授权登录'),
                      ),
                    ),
                  ),
                  if (syncState.isAuthorizing)
                    TextButton(
                      onPressed: () =>
                          ref.read(tickTickSyncProvider.notifier).cancelOAuth(),
                      child: const Text('取消等待'),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),
          // Collapsible direct token paste option
          _Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text(
                    '或直接粘贴 Access Token（进阶）',
                    style: TextStyle(fontSize: 14.5),
                  ),
                  trailing: Icon(
                    _showManualToken
                        ? CupertinoIcons.chevron_up
                        : CupertinoIcons.chevron_down,
                    size: 16,
                    color: palette.textMuted,
                  ),
                  onTap: () =>
                      setState(() => _showManualToken = !_showManualToken),
                ),
                if (_showManualToken)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(
                      children: [
                        TextField(
                          controller: _tokenController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            hintText: '粘贴已获取的 Bearer Access Token...',
                            filled: true,
                            fillColor: palette.pillBg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: ThingsColors.anytimeTeal,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: () async {
                              final ok = await ref
                                  .read(tickTickSyncProvider.notifier)
                                  .connectWithToken(_tokenController.text);
                              if (ok) {
                                _tokenController.clear();
                                _showSnack('Token 验证并同步成功！');
                              }
                            },
                            child: const Text('保存 Token 并立即同步'),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '映射说明：TickTick 清单 ↔ Things 项目，看板分区 ↔ 蓝字标题，子任务 ↔ 子清单；'
              '「今晚」与「某天」自动通过标签 #evening / #someday 保持跨端一致。',
              style: ThingsTypography.caption(palette.textMuted),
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
      child: child,
    );
  }
}
