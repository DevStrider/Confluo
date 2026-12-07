import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config/api_config.dart';
import '../models/post.dart';
import '../models/social_platform.dart';
import 'account_store.dart';
import 'api_client.dart';

/// A Twitch or Tumblr account the server is logged in to for this user.
class LinkedAccount {
  const LinkedAccount({required this.platform, required this.username});

  factory LinkedAccount.fromJson(Map<String, dynamic> json) => LinkedAccount(
    platform: SocialPlatform.fromName(json['platform'] as String),
    username: json['username'] as String,
  );

  final SocialPlatform platform;
  final String username;
}

/// One platform that failed during a refresh; the others were still saved.
class PlatformRefreshError {
  const PlatformRefreshError({required this.platform, required this.code, required this.message});

  factory PlatformRefreshError.fromJson(Map<String, dynamic> json) => PlatformRefreshError(
    platform: SocialPlatform.fromName(json['platform'] as String),
    code: json['code'] as String,
    message: json['message'] as String,
  );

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

  factory RefreshResult.fromJson(Map<String, dynamic> json) => RefreshResult(
    inserted: json['inserted'] as int,
    updated: json['updated'] as int,
    added: json['added'] as int,
    errors: [
      for (final e in json['errors'] as List) PlatformRefreshError.fromJson(e as Map<String, dynamic>),
    ],
  );

  /// Rows added to / already in the server's database.
  final int inserted;
  final int updated;

  /// Posts that are new in this user's feed.
  final int added;
  final List<PlatformRefreshError> errors;
}

/// Everything the app asks the Confluo server. Failures are [ApiException]s.
abstract class Backend {
  /// A session token the server accepts; makes a new session if needed.
  Future<String> ensureSession();

  Future<List<LinkedAccount>> me();

  /// The page to open in a browser to log in to [p].
  Uri authStartUri(SocialPlatform p, String token);

  Future<void> disconnect(SocialPlatform p);

  /// Makes the server fetch the latest posts into its database.
  Future<RefreshResult> refresh();

  /// The posts in the database, newest first.
  Future<List<Post>> feed({int limit = 300});
}

class BackendClient implements Backend {
  BackendClient({
    http.Client? http,
    String? baseUrl,
    required AccountStore store,
    this.timeout = const Duration(seconds: 15),
    this.refreshTimeout = const Duration(seconds: 60),
  }) : _http = http ?? _defaultClient(),
       _base = Uri.parse(baseUrl ?? ApiConfig.apiBaseUrl),
       _store = store;

  static http.Client _defaultClient() => http.Client();

  final http.Client _http;
  final Uri _base;
  final AccountStore _store;
  final Duration timeout;

  /// Longer, because the server waits for Twitch and Tumblr: several requests
  /// in a row that may take up to 10 seconds each.
  final Duration refreshTimeout;

  Future<String>? _newSession;

  @override
  Future<String> ensureSession() async {
    final token = await _token();
    try {
      await me();
      return token;
    } on ApiException catch (e) {
      // Only when the server doesn't know the token (its database was reset).
      // On any other error, a new session would lose the linked accounts.
      if (e.kind != ApiErrorKind.unauthorized) rethrow;
      return _createSession();
    }
  }

  @override
  Future<List<LinkedAccount>> me() => _call(
    'GET',
    '/api/me',
    (json) => [for (final a in json['accounts'] as List) LinkedAccount.fromJson(a as Map<String, dynamic>)],
  );

  @override
  Uri authStartUri(SocialPlatform p, String token) => _uri('/auth/${p.name}/start', {'session': token});

  @override
  Future<void> disconnect(SocialPlatform p) => _call('DELETE', '/api/accounts/${p.name}', (_) {});

  @override
  Future<RefreshResult> refresh() => _call(
    'POST',
    '/api/feed/refresh',
    (json) => RefreshResult.fromJson(json as Map<String, dynamic>),
    timeout: refreshTimeout,
  );

  @override
  Future<List<Post>> feed({int limit = 300}) => _call(
    'GET',
    '/api/feed',
    (json) => [for (final p in json['posts'] as List) Post.fromJson(p as Map<String, dynamic>)],
    query: {'limit': '$limit'},
  );

  Uri _uri(String path, [Map<String, String>? query]) => _base.replace(path: path, queryParameters: query);

  Future<String> _token() async => await _store.readSession() ?? await _createSession();

  /// Calls that need a new session at the same time share one.
  Future<String> _createSession() => _newSession ??= _requestSession().whenComplete(() => _newSession = null);

  Future<String> _requestSession() async {
    final token = await _send(http.Request('POST', _uri('/api/session')), (json) => json['token'] as String);
    await _store.saveSession(token);
    return token;
  }

  /// Sends a request as the signed-in user.
  Future<T> _call<T>(
    String method,
    String path,
    T Function(dynamic json) parse, {
    Map<String, String>? query,
    Duration? timeout,
  }) async {
    final request = http.Request(method, _uri(path, query));
    request.headers['Authorization'] = 'Bearer ${await _token()}';
    return _send(request, parse, timeout: timeout);
  }

  Future<T> _send<T>(http.Request request, T Function(dynamic json) parse, {Duration? timeout}) async {
    final http.Response res;
    try {
      res = await _http.send(request).then(http.Response.fromStream).timeout(timeout ?? this.timeout);
    } on TimeoutException {
      throw ApiException(ApiErrorKind.timeout, 'Confluo server took too long to answer.');
    } on Exception {
      throw ApiException(ApiErrorKind.network, 'Confluo server unreachable.');
    }

    final status = res.statusCode;
    final json = _tryDecode(res.bodyBytes);
    if (status < 200 || status >= 300) {
      final error = json is Map ? json['error'] : null;
      throw ApiException(
        status == 401 ? ApiErrorKind.unauthorized : ApiErrorKind.server,
        error is String ? error : 'Confluo server error (HTTP $status).',
        statusCode: status,
      );
    }
    try {
      return parse(json);
    } catch (_) {
      // Not our JSON: most likely another program answers at this address.
      throw ApiException(
        ApiErrorKind.badResponse,
        'Unexpected answer from the Confluo server.',
        statusCode: status,
      );
    }
  }

  static dynamic _tryDecode(List<int> body) {
    try {
      return jsonDecode(utf8.decode(body));
    } on FormatException {
      return null;
    }
  }
}
