import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// What went wrong talking to a platform, in a form the UI can act on.
enum ApiErrorKind { network, timeout, unauthorized, rateLimited, paymentRequired, server, badResponse, notConfigured }

class ApiException implements Exception {
  ApiException(this.kind, this.message, {this.statusCode});

  final ApiErrorKind kind;
  final String message;
  final int? statusCode;

  bool get needsReconnect => kind == ApiErrorKind.unauthorized;

  @override
  String toString() => message;
}

/// Thin JSON wrapper around `package:http` with timeouts and error mapping.
class ApiClient {
  ApiClient({http.Client? client, this.timeout = const Duration(seconds: 15)})
      : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  Future<dynamic> getJson(Uri uri, {Map<String, String>? headers}) =>
      _send(() => _client.get(uri, headers: headers));

  Future<dynamic> postJson(Uri uri, Object body, {Map<String, String>? headers}) =>
      _send(() => _client.post(
            uri,
            headers: {'Content-Type': 'application/json', ...?headers},
            body: jsonEncode(body),
          ));

  Future<dynamic> postForm(Uri uri, Map<String, String> fields, {Map<String, String>? headers}) =>
      _send(() => _client.post(uri, headers: headers, body: fields));

  Future<dynamic> _send(Future<http.Response> Function() request) async {
    final http.Response res;
    try {
      res = await request().timeout(timeout);
    } on TimeoutException {
      throw ApiException(ApiErrorKind.timeout, 'The server took too long to answer.');
    } catch (e) {
      throw ApiException(ApiErrorKind.network, 'Network error: $e');
    }

    final body = res.body.isEmpty ? null : _tryDecode(res.body);
    if (res.statusCode >= 200 && res.statusCode < 300) return body;

    final detail = _errorDetail(body) ?? 'HTTP ${res.statusCode}';
    final kind = switch (res.statusCode) {
      401 || 403 => ApiErrorKind.unauthorized,
      402 => ApiErrorKind.paymentRequired,
      429 => ApiErrorKind.rateLimited,
      >= 500 => ApiErrorKind.server,
      _ => ApiErrorKind.badResponse,
    };
    throw ApiException(kind, detail, statusCode: res.statusCode);
  }

  static dynamic _tryDecode(String s) {
    try {
      return jsonDecode(s);
    } on FormatException {
      return s;
    }
  }

  /// Pulls a readable message out of the error shapes the platforms use.
  static String? _errorDetail(dynamic body) {
    if (body is Map) {
      final err = body['error'];
      if (err is Map && err['message'] is String) return err['message'] as String; // Meta
      if (err is String) return body['error_description'] as String? ?? body['message'] as String? ?? err; // Mastodon, Bluesky
      if (body['detail'] is String) return body['detail'] as String; // X
      if (body['title'] is String) return body['title'] as String; // X
      if (body['message'] is String) return body['message'] as String;
    }
    return body is String && body.length < 200 ? body : null;
  }
}
