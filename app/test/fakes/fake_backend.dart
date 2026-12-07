import 'dart:async';

import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/backend_client.dart';

/// A [Backend] without a server: set what it returns, read what was called.
class FakeBackend implements Backend {
  String token = 'tok';
  List<LinkedAccount> accounts = [];
  RefreshResult refreshResult = const RefreshResult(inserted: 0, updated: 0, added: 0);
  List<Post> posts = [];

  /// While set, [refresh] waits for it, like a slow server.
  Completer<void>? refreshGate;

  /// Method name → what that method throws, e.g. `errors['refresh'] = ...`.
  final errors = <String, Object>{};

  /// Method name → how often it was called.
  final calls = <String, int>{};

  Future<T> _answer<T>(String method, T Function() result) async {
    calls[method] = (calls[method] ?? 0) + 1;
    final error = errors[method];
    if (error != null) throw error;
    return result();
  }

  @override
  Future<String> ensureSession() => _answer('ensureSession', () => token);

  @override
  Future<List<LinkedAccount>> me() => _answer('me', () => [...accounts]);

  @override
  Uri authStartUri(SocialPlatform p, String token) =>
      Uri.parse('http://server.test/auth/${p.name}/start?session=$token');

  @override
  Future<void> disconnect(SocialPlatform p) =>
      _answer('disconnect', () => accounts.removeWhere((a) => a.platform == p));

  @override
  Future<RefreshResult> refresh() async {
    await refreshGate?.future;
    return _answer('refresh', () => refreshResult);
  }

  @override
  Future<List<Post>> feed({int limit = 300}) => _answer('feed', () => posts.take(limit).toList());
}
