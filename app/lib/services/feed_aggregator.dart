import '../models/post.dart';
import '../models/social_account.dart';
import 'api_client.dart';
import 'backend_client.dart';
import 'sources/demo_source.dart';

/// A per-account failure that should not break the whole feed.
class AccountError {
  const AccountError(this.account, this.error);

  final SocialAccount account;
  final Object error;

  bool get needsReconnect => error is ApiException && (error as ApiException).needsReconnect;

  String get message {
    final e = error;
    if (e is ApiException) {
      return switch (e.kind) {
        ApiErrorKind.unauthorized => 'Login expired. Reconnect ${account.platform.label}.',
        ApiErrorKind.rateLimited => '${account.platform.label} rate limit reached. Try again later.',
        ApiErrorKind.paymentRequired => '${account.platform.label} needs a paid API plan for this.',
        ApiErrorKind.timeout || ApiErrorKind.network =>
          'Chakra connection lost: could not reach ${account.platform.label}. Check your connection.',
        _ => 'Jutsu failed on ${account.platform.label}: ${e.message}',
      };
    }
    return 'Jutsu failed on ${account.platform.label}: $e';
  }
}

/// The Confluo server itself could not be reached (offline, server stopped).
class BackendUnavailable implements Exception {
  const BackendUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

class AggregateResult {
  const AggregateResult({
    required this.posts,
    required this.errors,
    required this.fetchedAt,
    this.duplicatesRemoved = 0,
    this.inserted = 0,
    this.updated = 0,
    this.added = 0,
    this.fromServer = false,
  });

  /// Merged, de-duplicated, newest first.
  final List<Post> posts;
  final List<AccountError> errors;
  final DateTime fetchedAt;

  /// Posts that came back more than once in this fetch and were merged.
  final int duplicatesRemoved;

  /// What the server's refresh did: rows new to the database, rows already
  /// stored, and posts new to this user's feed.
  final int inserted;
  final int updated;
  final int added;

  /// Whether real accounts were refreshed through the server.
  final bool fromServer;
}

/// Loads the demo crew locally and real accounts through the Confluo server,
/// then merges everything by time.
class FeedAggregator {
  FeedAggregator(this.backend, this.demo);

  final Backend backend;
  final DemoSource demo;

  /// Throws [BackendUnavailable] when real accounts are linked but the server
  /// can't be reached, so the caller can keep the posts it already has.
  Future<AggregateResult> fetchAll(List<SocialAccount> accounts, {int perAccount = 30}) async {
    final demoAccounts = accounts.where((a) => a.isDemo).toList();
    final real = accounts.where((a) => !a.isDemo).toList();

    final demoResults = Future.wait(demoAccounts.map((a) => demo.fetchFeed(a, limit: perAccount)));

    final posts = <Post>[];
    final errors = <AccountError>[];
    RefreshResult? refresh;
    if (real.isNotEmpty) {
      try {
        refresh = await backend.refresh();
        final byPlatform = {for (final a in real) a.platform: a};
        for (final e in refresh.errors) {
          final account = byPlatform[e.platform];
          if (account != null) errors.add(AccountError(account, ApiException(_kindFor(e.code), e.message)));
        }
        for (final p in await backend.feed()) {
          final account = byPlatform[p.platform];
          if (account != null) posts.add(p.withAccountId(account.id));
        }
      } on ApiException catch (e) {
        if (e.kind == ApiErrorKind.network || e.kind == ApiErrorKind.timeout) {
          throw BackendUnavailable(e.message);
        }
        for (final a in real) {
          errors.add(AccountError(a, e));
        }
      }
    }
    for (final r in await demoResults) {
      posts.addAll(r.posts);
    }

    final merged = merge(posts);
    return AggregateResult(
      posts: merged,
      errors: errors,
      fetchedAt: DateTime.now(),
      duplicatesRemoved: posts.length - merged.length,
      inserted: refresh?.inserted ?? 0,
      updated: refresh?.updated ?? 0,
      added: refresh?.added ?? 0,
      fromServer: refresh != null,
    );
  }

  static ApiErrorKind _kindFor(String code) => switch (code) {
    'reconnect' => ApiErrorKind.unauthorized,
    'network' => ApiErrorKind.network,
    _ => ApiErrorKind.server,
  };

  /// De-duplicates by platform + id and sorts newest first.
  static List<Post> merge(Iterable<Post> posts) {
    final byKey = <String, Post>{for (final p in posts) p.key: p};
    return byKey.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }
}
