import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/data/models/vps_sync_models.dart';
import 'package:things_clone/data/services/settings_storage.dart';
import 'package:things_clone/data/services/vps_sync_service.dart';
import 'package:things_clone/providers/database_provider.dart';
import 'package:uuid/uuid.dart';

final vpsSyncServiceProvider = Provider<VpsSyncService>((ref) {
  final svc = VpsSyncService(db: ref.watch(appDatabaseProvider));
  ref.onDispose(svc.dispose);
  return svc;
});

class VpsSyncState {
  final VpsSyncConfig config;
  final bool isSyncing;
  final bool isTesting;
  final String? lastError;
  final String? lastSummary;

  const VpsSyncState({
    this.config = const VpsSyncConfig(),
    this.isSyncing = false,
    this.isTesting = false,
    this.lastError,
    this.lastSummary,
  });

  bool get isConnected => config.isConfigured;

  VpsSyncState copyWith({
    VpsSyncConfig? config,
    bool? isSyncing,
    bool? isTesting,
    String? lastError,
    bool clearError = false,
    String? lastSummary,
  }) {
    return VpsSyncState(
      config: config ?? this.config,
      isSyncing: isSyncing ?? this.isSyncing,
      isTesting: isTesting ?? this.isTesting,
      lastError: clearError ? null : (lastError ?? this.lastError),
      lastSummary: lastSummary ?? this.lastSummary,
    );
  }
}

class VpsSyncNotifier extends Notifier<VpsSyncState> {
  static const _uuid = Uuid();
  Timer? _debouncedPushTimer;

  @override
  VpsSyncState build() {
    ref.onDispose(() {
      _debouncedPushTimer?.cancel();
    });
    return const VpsSyncState();
  }

  Future<void> loadSaved() async {
    var saved = await SettingsStorage.loadVpsSyncConfig();
    if (saved.deviceId.isEmpty) {
      saved = saved.copyWith(
        deviceId: 'android-${_uuid.v4().substring(0, 8)}',
      );
      await SettingsStorage.saveVpsSyncConfig(saved);
    }
    state = state.copyWith(config: saved);
    if (saved.isConfigured && saved.autoSync) {
      unawaited(syncNow(silent: true));
    }
  }

  Future<void> setAutoSync(bool enabled) async {
    final next = state.config.copyWith(autoSync: enabled);
    state = state.copyWith(config: next);
    await SettingsStorage.saveVpsSyncConfig(next);
  }

  /// Validates server reachability & Bearer token, saves credentials, then runs initial sync.
  Future<bool> testAndConnect({
    required String serverUrl,
    required String token,
  }) async {
    if (state.isTesting || state.isSyncing) return false;
    state = state.copyWith(isTesting: true, clearError: true);

    try {
      final deviceId = state.config.deviceId.isEmpty
          ? 'android-${_uuid.v4().substring(0, 8)}'
          : state.config.deviceId;
      final candidate = state.config.copyWith(
        serverUrl: serverUrl.trim(),
        token: token.trim(),
        deviceId: deviceId,
      );

      await ref.read(vpsSyncServiceProvider).verifyConnection(
            serverUrl: candidate.serverUrl,
            token: candidate.token,
          );

      // If switching to a different server URL, reset cursors cleanly
      final urlChanged =
          candidate.normalizedBaseUrl != state.config.normalizedBaseUrl;
      final saved = urlChanged
          ? candidate.copyWith(
              lastServerSeq: 0,
              lastPushedAtMs: 0,
              clearLastSync: true,
            )
          : candidate;

      await SettingsStorage.saveVpsSyncConfig(saved);
      state = state.copyWith(
        config: saved,
        isTesting: false,
        clearError: true,
      );
      return await syncNow();
    } catch (e) {
      state = state.copyWith(
        isTesting: false,
        lastError: e.toString(),
      );
      return false;
    }
  }

  Future<bool> syncNow({bool silent = false}) async {
    if (!state.config.isConfigured || state.isSyncing) return false;
    state = state.copyWith(isSyncing: true, clearError: !silent);

    try {
      final report =
          await ref.read(vpsSyncServiceProvider).syncAll(state.config);
      final updated = state.config.copyWith(
        lastServerSeq: report.serverSeq,
        lastPushedAtMs: report.nextPushedAtMs,
        lastSyncAt: DateTime.now(),
      );
      await SettingsStorage.saveVpsSyncConfig(updated);

      final summary =
          '版本 #${report.serverSeq} · 上传 ${report.accepted} 条 · 拉取 ${report.pulled} 条'
          '${report.conflictsResolved > 0 ? '（自动合并 ${report.conflictsResolved} 处冲突）' : ''}';
      state = state.copyWith(
        config: updated,
        isSyncing: false,
        lastSummary: summary,
        clearError: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isSyncing: false,
        lastError: silent ? null : e.toString(),
      );
      return false;
    }
  }

  /// Debounced background delta push triggered after any local edit/completion/delete.
  void scheduleAutoSync() {
    if (!state.config.isConfigured || !state.config.autoSync) return;
    _debouncedPushTimer?.cancel();
    _debouncedPushTimer = Timer(const Duration(milliseconds: 1200), () {
      unawaited(syncNow(silent: true));
    });
  }

  Future<bool> forceFullResync() async {
    if (!state.config.isConfigured) return false;
    final reset = state.config.copyWith(
      lastServerSeq: 0,
      lastPushedAtMs: 0,
    );
    await SettingsStorage.saveVpsSyncConfig(reset);
    state = state.copyWith(config: reset);
    return syncNow();
  }

  Future<void> disconnect() async {
    _debouncedPushTimer?.cancel();
    final cleared = state.config.copyWith(
      token: '',
      lastServerSeq: 0,
      lastPushedAtMs: 0,
      clearLastSync: true,
    );
    await SettingsStorage.saveVpsSyncConfig(cleared);
    state = VpsSyncState(config: cleared);
  }
}

final vpsSyncProvider = NotifierProvider<VpsSyncNotifier, VpsSyncState>(
  VpsSyncNotifier.new,
);
