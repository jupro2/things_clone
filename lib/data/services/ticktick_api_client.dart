import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:things_clone/data/models/ticktick_models.dart';
import 'package:url_launcher/url_launcher.dart';

class TickTickApiException implements Exception {
  final int statusCode;
  final String message;

  const TickTickApiException(this.statusCode, this.message);

  @override
  String toString() => 'TickTick API ($statusCode): $message';
}

/// Official TickTick Global (ticktick.com) Open API v1 client + OAuth 2.0 loopback handler.
class TickTickApiClient {
  static const String oauthAuthorizeUrl = 'https://ticktick.com/oauth/authorize';
  static const String oauthTokenUrl = 'https://ticktick.com/oauth/token';
  static const String apiBaseUrl = 'https://api.ticktick.com/open/v1';
  static const int loopbackPort = 8765;
  static const String redirectUri = 'http://127.0.0.1:$loopbackPort/callback';

  final http.Client _http;
  HttpServer? _activeOAuthServer;

  TickTickApiClient({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  void dispose() {
    _activeOAuthServer?.close(force: true);
    _http.close();
  }

  void cancelPendingOAuth() {
    _activeOAuthServer?.close(force: true);
    _activeOAuthServer = null;
  }

  /// Launches TickTick Global OAuth 2.0 in external browser and listens on
  /// http://127.0.0.1:8765/callback to capture the authorization code automatically.
  Future<String> authorizeViaLoopback({
    required String clientId,
    required String clientSecret,
    Duration timeout = const Duration(minutes: 3),
  }) async {
    cancelPendingOAuth();
    final state = DateTime.now().millisecondsSinceEpoch.toString();
    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      loopbackPort,
      shared: true,
    );
    _activeOAuthServer = server;

    final completer = Completer<String>();
    final sub = server.listen((HttpRequest req) async {
      if (req.uri.path != '/callback') {
        req.response
          ..statusCode = HttpStatus.notFound
          ..write('Not Found');
        await req.response.close();
        return;
      }
      final code = req.uri.queryParameters['code'];
      final err = req.uri.queryParameters['error'];

      req.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.html
        ..write(
          code != null
              ? '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
                  '<style>body{font-family:-apple-system,sans-serif;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0;background:#F4F5F8;color:#1D222B;}'
                  '.card{background:#fff;padding:32px 28px;border-radius:18px;box-shadow:0 8px 28px rgba(0,0,0,.08);text-align:center;max-width:340px;}'
                  '.ok{color:#2B7BF6;font-size:42px;margin-bottom:8px;}h2{margin:0 0 8px;}p{color:#78808E;font-size:14px;margin:0;}</style></head>'
                  '<body><div class="card"><div class="ok">✓</div><h2>TickTick 授权成功</h2><p>现在可以切回 Things 应用了</p></div></body></html>'
              : '<!doctype html><html><head><meta charset="utf-8"></head><body><h3>授权未完成：${err ?? "已取消"}</h3></body></html>',
        );
      await req.response.close();

      if (!completer.isCompleted) {
        if (code != null && code.isNotEmpty) {
          completer.complete(code);
        } else {
          completer.completeError(
            TickTickApiException(400, err ?? '未收到授权码'),
          );
        }
      }
    });

    final authUri = Uri.parse(oauthAuthorizeUrl).replace(queryParameters: {
      'client_id': clientId.trim(),
      'scope': 'tasks:read tasks:write',
      'state': state,
      'redirect_uri': redirectUri,
      'response_type': 'code',
    });

    final launched = await launchUrl(
      authUri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched) {
      await sub.cancel();
      await server.close(force: true);
      _activeOAuthServer = null;
      throw const TickTickApiException(0, '无法打开浏览器进行 TickTick 授权');
    }

    try {
      final code = await completer.future.timeout(timeout);
      return await exchangeAuthorizationCode(
        clientId: clientId,
        clientSecret: clientSecret,
        code: code,
      );
    } finally {
      await sub.cancel();
      await server.close(force: true);
      _activeOAuthServer = null;
    }
  }

  Future<String> exchangeAuthorizationCode({
    required String clientId,
    required String clientSecret,
    required String code,
  }) async {
    final basicAuth = base64Encode(
      utf8.encode('${clientId.trim()}:${clientSecret.trim()}'),
    );
    final resp = await _http.post(
      Uri.parse(oauthTokenUrl),
      headers: {
        'Authorization': 'Basic $basicAuth',
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: {
        'code': code.trim(),
        'grant_type': 'authorization_code',
        'scope': 'tasks:read tasks:write',
        'redirect_uri': redirectUri,
      },
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw TickTickApiException(resp.statusCode, resp.body);
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final token = data['access_token']?.toString() ?? '';
    if (token.isEmpty) {
      throw const TickTickApiException(500, '响应中缺少 access_token');
    }
    return token;
  }

  Map<String, String> _authHeaders(String accessToken) => {
        'Authorization': 'Bearer ${accessToken.trim()}',
        'Content-Type': 'application/json',
      };

  void _ensureOk(http.Response resp) {
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw TickTickApiException(
        resp.statusCode,
        resp.body.isNotEmpty ? resp.body : 'HTTP ${resp.statusCode}',
      );
    }
  }

  // ==================== Projects ====================

  Future<List<TickTickProject>> getProjects(String accessToken) async {
    final resp = await _http.get(
      Uri.parse('$apiBaseUrl/project'),
      headers: _authHeaders(accessToken),
    );
    _ensureOk(resp);
    final raw = jsonDecode(resp.body) as List<dynamic>;
    return raw
        .whereType<Map<String, dynamic>>()
        .map(TickTickProject.fromJson)
        .toList();
  }

  Future<TickTickProjectData> getProjectData(
    String accessToken,
    String projectId,
  ) async {
    final resp = await _http.get(
      Uri.parse('$apiBaseUrl/project/$projectId/data'),
      headers: _authHeaders(accessToken),
    );
    _ensureOk(resp);
    if (resp.body.trim().isEmpty) return const TickTickProjectData();
    return TickTickProjectData.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  /// Fetches Inbox tasks (Open API v1 exposes the Inbox via projectId "inbox").
  Future<TickTickProjectData?> getInboxData(
    String accessToken, {
    String? knownInboxId,
  }) async {
    final candidates = <String>[
      if (knownInboxId != null && knownInboxId.isNotEmpty) knownInboxId,
      'inbox',
    ];
    for (final pid in candidates) {
      try {
        return await getProjectData(accessToken, pid);
      } catch (_) {
        // Try next candidate
      }
    }
    return null;
  }

  Future<TickTickProject> createProject(
    String accessToken, {
    required String name,
    String? color,
  }) async {
    final resp = await _http.post(
      Uri.parse('$apiBaseUrl/project'),
      headers: _authHeaders(accessToken),
      body: jsonEncode({
        'name': name,
        'color': ?color,
        'viewMode': 'list',
        'kind': 'TASK',
      }),
    );
    _ensureOk(resp);
    return TickTickProject.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<TickTickProject> updateProject(
    String accessToken,
    String projectId, {
    required String name,
  }) async {
    final resp = await _http.post(
      Uri.parse('$apiBaseUrl/project/$projectId'),
      headers: _authHeaders(accessToken),
      body: jsonEncode({'name': name}),
    );
    _ensureOk(resp);
    return TickTickProject.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<void> deleteProject(String accessToken, String projectId) async {
    final resp = await _http.delete(
      Uri.parse('$apiBaseUrl/project/$projectId'),
      headers: _authHeaders(accessToken),
    );
    _ensureOk(resp);
  }

  // ==================== Tasks ====================

  Future<TickTickTask> createTask(
    String accessToken,
    Map<String, dynamic> body,
  ) async {
    final resp = await _http.post(
      Uri.parse('$apiBaseUrl/task'),
      headers: _authHeaders(accessToken),
      body: jsonEncode(body),
    );
    _ensureOk(resp);
    return TickTickTask.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<TickTickTask> updateTask(
    String accessToken,
    String taskId,
    Map<String, dynamic> body,
  ) async {
    final resp = await _http.post(
      Uri.parse('$apiBaseUrl/task/$taskId'),
      headers: _authHeaders(accessToken),
      body: jsonEncode({...body, 'id': taskId}),
    );
    _ensureOk(resp);
    return TickTickTask.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<void> completeTask(
    String accessToken, {
    required String projectId,
    required String taskId,
  }) async {
    final resp = await _http.post(
      Uri.parse('$apiBaseUrl/project/$projectId/task/$taskId/complete'),
      headers: _authHeaders(accessToken),
    );
    _ensureOk(resp);
  }

  Future<void> deleteTask(
    String accessToken, {
    required String projectId,
    required String taskId,
  }) async {
    final resp = await _http.delete(
      Uri.parse('$apiBaseUrl/project/$projectId/task/$taskId'),
      headers: _authHeaders(accessToken),
    );
    _ensureOk(resp);
  }
}
