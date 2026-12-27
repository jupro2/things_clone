import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:things_clone/data/models/ticktick_models.dart';
import 'package:things_clone/data/services/settings_storage.dart';
import 'package:things_clone/data/services/ticktick_api_client.dart';
import 'package:things_clone/data/services/ticktick_sync_service.dart';
import 'package:things_clone/providers/database_provider.dart';

final tickTickApiClientProvider = Provider<TickTickApiClient>((ref) {
  final client = TickTickApiClient();
  ref.onDispose(client.dispose);
  return client;
});

final tickTickSyncServiceProvider = Provider<TickTickSyncService>((ref) {
  return TickTickSyncService(
    db: ref.watch(appDatabaseProvider),
    api: ref.watch(tickTickApiClientProvider),
  );
});

class TickTickSyncState {
  final TickTickConfig config;
  final bool isSyncing;
  final bool isAuthorizing;
  final String? lastError;
  final String? lastSummary;

  const TickTickSyncState({
    this.config = const TickTickConfig(),
    this.isSyncing = false,
    this.isAuthorizing = false,
    this.lastError,
    this.lastSummary,
  });

  bool get isConnected => config.isConnected;

  TickTickSyncState copyWith({
    TickTickConfig? config,
    bool? isSyncing,
    bool? isAuthorizing,
    String? lastError,
    bool clearError = false,
    String? lastSummary,
  }) {
    return TickTickSyncState(
      config: config ?? this.config,
      isSyncing: isSyncing ?? this.isSyncing,
      isAuthorizing: isAuthorizing ?? this.isAuthorizing,
      lastError: clearError ? null : (lastError ?? this.lastError),
      lastSummary: lastSummary ?? this.lastSummary,
    );
  }
}

class TickTickSyncNotifier extends Notifier<TickTickSyncState> {
  @override
  TickTickSyncState build() => const TickTickSyncState();

  Future<void> loadSaved() async {
    final saved = await SettingsStorage.loadTickTickConfig();
    state = state.copyWith(config: saved);
    if (saved.isConnected && saved.autoSync) {
      syncNow(silent: true);
    }
  }

  Future<void> saveCredentials({
    required String clientId,
    required String clientSecret,
  }) async {
    final next = state.config.copyWith(
      clientId: clientId.trim(),
      clientSecret: clientSecret.trim(),
    );
    state = state.copyWith(config: next, clearError: true);
    await SettingsStorage.saveTickTickConfig(next);
  }

  Future<void> setAutoSync(bool enabled) async {
    final next = state.config.copyWith(autoSync: enabled);
    state = state.copyWith(config: next);
    await SettingsStorage.saveTickTickConfig(next);
  }

  /// Connects using official OAuth 2.0 loopback flow on http://127.0.0.1:8765/callback.
  Future<bool> authorizeWithOAuth({
    required String clientId,
    required String clientSecret,
  }) async {
    if (state.isAuthorizing) return false;
    await saveCredentials(clientId: clientId, clientSecret: clientSecret);
    state = state.copyWith(isAuthorizing: true, clearError: true);

    try {
      final token = await ref
          .read(tickTickApiClientProvider)
          .authorizeViaLoopback(
            clientId: clientId,
            clientSecret: clientSecret,
          );
      final updated = state.config.copyWith(accessToken: token);
      await SettingsStorage.saveTickTickConfig(updated);
      state = state.copyWith(
        config: updated,
        isAuthorizing: false,
        clearError: true,
      );
      await syncNow();
      return true;
    } catch (e) {
      state = state.copyWith(
        isAuthorizing: false,
        lastError: e.toString(),
      );
      return false;
    }
  }

  void cancelOAuth() {
    ref.read(tickTickApiClientProvider).cancelPendingOAuth();
    state = state.copyWith(isAuthorizing: false);
  }

  /// Direct Access Token connection (alternative to interactive OAuth).
  Future<bool> connectWithToken(String accessToken) async {
    final trimmed = accessToken.trim();
    if (trimmed.isEmpty) return false;
    final updated = state.config.copyWith(accessToken: trimmed);
    await SettingsStorage.saveTickTickConfig(updated);
    state = state.copyWith(config: updated, clearError: true);
    return syncNow();
  }

  Future<void> disconnect() async {
    final cleared = state.config.copyWith(
      accessToken: '',
      clearInboxId: true,
      clearLastSync: true,
    );
    await SettingsStorage.saveTickTickConfig(cleared);
    state = TickTickSyncState(config: cleared);
  }

  Future<bool> syncNow({bool silent = false}) async {
    if (!state.config.isConnected || state.isSyncing) return false;
    state = state.copyWith(isSyncing: true, clearError: !silent);

    try {
      final report =
          await ref.read(tickTickSyncServiceProvider).syncAll(state.config);
      final updated = state.config.copyWith(
        inboxProjectId: report.discoveredInboxId ?? state.config.inboxProjectId,
        lastSyncAt: DateTime.now(),
      );
      await SettingsStorage.saveTickTickConfig(updated);

      final summary =
          '已同步 ${report.projectsSynced} 个清单、${report.tasksSynced} 条待办'
          '${report.pushedLocalTasks > 0 ? '，上传 ${report.pushedLocalTasks} 条本地任务' : ''}';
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
}

final tickTickSyncProvider =
    NotifierProvider<TickTickSyncNotifier, TickTickSyncState>(
  TickTickSyncNotifier.new,
);
