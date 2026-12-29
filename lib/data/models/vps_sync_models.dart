class VpsSyncConfig {
  final String serverUrl;
  final String token;
  final String deviceId;
  final int lastServerSeq;
  final int lastPushedAtMs;
  final bool autoSync;
  final DateTime? lastSyncAt;

  const VpsSyncConfig({
    this.serverUrl = '',
    this.token = '',
    this.deviceId = '',
    this.lastServerSeq = 0,
    this.lastPushedAtMs = 0,
    this.autoSync = true,
    this.lastSyncAt,
  });

  bool get isConfigured =>
      serverUrl.trim().isNotEmpty && token.trim().isNotEmpty;

  String get normalizedBaseUrl {
    var url = serverUrl.trim();
    if (url.isEmpty) return '';
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  VpsSyncConfig copyWith({
    String? serverUrl,
    String? token,
    String? deviceId,
    int? lastServerSeq,
    int? lastPushedAtMs,
    bool? autoSync,
    DateTime? lastSyncAt,
    bool clearLastSync = false,
  }) {
    return VpsSyncConfig(
      serverUrl: serverUrl ?? this.serverUrl,
      token: token ?? this.token,
      deviceId: deviceId ?? this.deviceId,
      lastServerSeq: lastServerSeq ?? this.lastServerSeq,
      lastPushedAtMs: lastPushedAtMs ?? this.lastPushedAtMs,
      autoSync: autoSync ?? this.autoSync,
      lastSyncAt: clearLastSync ? null : (lastSyncAt ?? this.lastSyncAt),
    );
  }

  Map<String, dynamic> toJson() => {
        'serverUrl': serverUrl,
        'token': token,
        'deviceId': deviceId,
        'lastServerSeq': lastServerSeq,
        'lastPushedAtMs': lastPushedAtMs,
        'autoSync': autoSync,
        'lastSyncAt': lastSyncAt?.toIso8601String(),
      };

  factory VpsSyncConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const VpsSyncConfig();
    final rawSyncAt = json['lastSyncAt'] as String?;
    return VpsSyncConfig(
      serverUrl: json['serverUrl'] as String? ?? '',
      token: json['token'] as String? ?? '',
      deviceId: json['deviceId'] as String? ?? '',
      lastServerSeq: (json['lastServerSeq'] as num?)?.toInt() ?? 0,
      lastPushedAtMs: (json['lastPushedAtMs'] as num?)?.toInt() ?? 0,
      autoSync: json['autoSync'] as bool? ?? true,
      lastSyncAt: rawSyncAt != null ? DateTime.tryParse(rawSyncAt) : null,
    );
  }
}

class VpsHealthInfo {
  final String status;
  final String protocol;
  final int serverSeq;
  final int activeEntities;

  const VpsHealthInfo({
    required this.status,
    required this.protocol,
    required this.serverSeq,
    required this.activeEntities,
  });

  factory VpsHealthInfo.fromJson(Map<String, dynamic> json) {
    return VpsHealthInfo(
      status: json['status'] as String? ?? '',
      protocol: json['protocol'] as String? ?? 'v1',
      serverSeq: (json['serverSeq'] as num?)?.toInt() ?? 0,
      activeEntities: (json['activeEntities'] as num?)?.toInt() ?? 0,
    );
  }
}

class VpsSyncReport {
  final int serverSeq;
  final int accepted;
  final int pulled;
  final int conflictsResolved;
  final int nextPushedAtMs;

  const VpsSyncReport({
    required this.serverSeq,
    required this.accepted,
    required this.pulled,
    required this.conflictsResolved,
    required this.nextPushedAtMs,
  });
}

class VpsSyncException implements Exception {
  final int statusCode;
  final String message;

  const VpsSyncException(this.statusCode, this.message);

  @override
  String toString() => message;
}
