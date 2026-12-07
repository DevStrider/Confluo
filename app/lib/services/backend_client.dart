import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../models/post.dart';
import '../models/social_platform.dart';
import 'account_store.dart';
import 'api_client.dart';

/// A Twitch or Tumblr login the server holds for this session.
class LinkedAccount {
  const LinkedAccount({required this.platform, required this.username});

  final SocialPlatform platform;
  final String username;
}

/// One platform that failed during `POST /api/feed/refresh`.
class PlatformRefreshError {
  const PlatformRefreshError({required this.platform, required this.code, required this.message});

  final SocialPlatform platform;

  /// `reconnect`, `network` or `failed`.
  final String code;
  final String message;
}

class RefreshResult {
  const RefreshResult({
    required this.inserted,
    required this.updated,
    required this.added,
    this.errors = const [],
  });

  /// Rows new to the database.
  final int inserted;

  /// Rows that were already stored and got refreshed.
  final int updated;

  /// Posts new to this user's feed.
  final int added;
  final List<PlatformRefreshError> errors;
}

/// Every call the app makes to the Confluo server.
abstract class Backend {
  /// The stored session token, creating a session on the server if needed.
  Future<String> ensureSession();

  Future<List<LinkedAccount>> me();

  /// Where the login browser starts for [p].
  Uri authStartUri(SocialPlatform p, String token);

  Future<void> disconnect(SocialPlatform p);

  Future<RefreshResult> refresh();

  /// The latest stored posts, newest first.
  Future<List<Post>> feed({int limit = 300});
}

class BackendClient implements Backend {
  BackendClient({http.Client? http, String? baseUrl, required AccountStore store})
    : _http = http ?? _newClient(),
      _base = Uri.parse(baseUrl ?? ApiConfig.apiBaseUrl),
      _store = store;

  static const timeout = Duration(seconds: 15);

  final http.Client _http;
  final Uri _base;
  final AccountStore _store;
  String? _token;

  static http.Client _newClient() => http.Client();

  Uri _url(String path, [Map<String, String>? query]) =>
      _base.replace(path: '${_base.path.replaceAll(RegExp(r'/$'), '')}$path', queryParameters: query);

  @override
  Future<String> ensureSession() async {
    if (_token != null) return _token!;
    final stored = await _store.readSession();
    if (stored != null) {
      try {
        await _send('GET', '/api/me', token: stored);
        return _token = stored;
      } on ApiException catch (e) {
        // The server forgot the session (its database was reset): start over.
        if (e.kind != ApiErrorKind.unauthorized) rethrow;
      }
    }
    final body = await _send('POST', '/api/session') as Map<String, dynamic>;
    final token = body['token'] as String;
    await _store.saveSession(token);
    return _token = token;
  }

  @override
  Future<List<LinkedAccount>> me() async {
    final body = await _authed('GET', '/api/me') as Map<String, dynamic>;
    return [
      for (final a in (body['accounts'] as List).cast<Map<String, dynamic>>())
        if (SocialPlatform.values.any((p) => p.name == a['platform']))
          LinkedAccount(
            platform: SocialPlatform.fromName(a['platform'] as String),
            username: a['username'] as String,
          ),
    ];
  }

  @override
  Uri authStartUri(SocialPlatform p, String token) => _url('/auth/${p.name}/start', {'session': token});

  @override
  Future<void> disconnect(SocialPlatform p) => _authed('DELETE', '/api/accounts/${p.name}');

  @override
  Future<RefreshResult> refresh() async {
    final body = await _authed('POST', '/api/feed/refresh') as Map<String, dynamic>;
    return RefreshResult(
      inserted: body['inserted'] as int? ?? 0,
      updated: body['updated'] as int? ?? 0,
      added: body['added'] as int? ?? 0,
      errors: [
        for (final e in (body['errors'] as List? ?? const []).cast<Map<String, dynamic>>())
          if (SocialPlatform.values.any((p) => p.name == e['platform']))
            PlatformRefreshError(
              platform: SocialPlatform.fromName(e['platform'] as String),
              code: e['code'] as String? ?? 'failed',
              message: e['message'] as String? ?? 'Refresh failed.',
            ),
      ],
    );
  }

  @override
  Future<List<Post>> feed({int limit = 300}) async {
    final body = await _authed('GET', '/api/feed', {'limit': '$limit'}) as Map<String, dynamic>;
    return [for (final p in (body['posts'] as List).cast<Map<String, dynamic>>()) Post.fromJson(p)];
  }

  Future<dynamic> _authed(String method, String path, [Map<String, String>? query]) async {
    try {
      return await _send(method, path, query: query, token: await ensureSession());
    } on ApiException catch (e) {
      // Session lost while the app was open: get a new one and try once more.
      if (e.kind != ApiErrorKind.unauthorized || _token == null) rethrow;
      _token = null;
      await _store.clearSession();
      return _send(method, path, query: query, token: await ensureSession());
    }
  }

  Future<dynamic> _send(String method, String path, {Map<String, String>? query, String? token}) async {
    final req = http.Request(method, _url(path, query));
    if (token != null) req.headers['Authorization'] = 'Bearer $token';

    final http.Response res;
    try {
      res = await http.Response.fromStream(await _http.send(req).timeout(timeout)).timeout(timeout);
    } on TimeoutException {
      throw ApiException(ApiErrorKind.timeout, 'The Confluo server took too long to answer.');
    } on SocketException {
      throw ApiException(ApiErrorKind.network, 'Confluo server unreachable.');
    } on http.ClientException {
      throw ApiException(ApiErrorKind.network, 'Confluo server unreachable.');
    }

    final body = res.body.isEmpty ? null : _tryDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) return body;

    final message =
        body is Map && body['error'] is String ? body['error'] as String : 'HTTP ${res.statusCode}';
    throw ApiException(
      res.statusCode == 401 ? ApiErrorKind.unauthorized : ApiErrorKind.server,
      message,
      statusCode: res.statusCode,
    );
  }

  static dynamic _tryDecode(String s) {
    try {
      return jsonDecode(s);
    } on FormatException {
      return s;
    }
  }
}
