import '../models/post.dart';
import '../models/social_account.dart';
import 'api_client.dart';
import 'backend_client.dart';
import 'sources/demo_source.dart';

/// A per-account failure that should not break the whole feed.
class AccountError {
  const AccountError(this.account, this.error);

  final SocialAccount account;
  final ApiException error;

  bool get needsReconnect => error.needsReconnect;

  String get message => switch (error.kind) {
    ApiErrorKind.unauthorized => 'Login expired. Reconnect ${account.platform.label}.',
    ApiErrorKind.timeout || ApiErrorKind.network =>
      'Chakra connection lost: could not reach ${account.platform.label}. Check your connection.',
    // The server's message names the platform.
    _ => 'Jutsu failed: ${error.message}',
  };
}

/// The Confluo server itself failed, so nothing could be loaded from it.
class BackendUnavailable implements Exception {
  const BackendUnavailable(this.message, {this.sessionLost = false});

  factory BackendUnavailable.from(ApiException e) => switch (e.kind) {
    ApiErrorKind.network ||
    ApiErrorKind.timeout => const BackendUnavailable('Chakra connection lost: Confluo server unreachable.'),
    _ => BackendUnavailable(
      'Jutsu failed on the Confluo server: ${e.message}',
      sessionLost: e.kind == ApiErrorKind.unauthorized,
    ),
  };

  final String message;

  /// The server doesn't know this app's session (its database was reset).
  final bool sessionLost;

  @override
  String toString() => message;
}

class AggregateResult {
  const AggregateResult({
    required this.posts,
    required this.errors,
    required this.fetchedAt,
    this.inserted = 0,
    this.updated = 0,
    this.added = 0,
    this.duplicatesRemoved = 0,
  });

  /// Merged, de-duplicated, newest first.
  final List<Post> posts;
  final List<AccountError> errors;
  final DateTime fetchedAt;

  /// The server's counts, see [RefreshResult]; 0 for demo accounts.
  final int inserted;
  final int updated;
  final int added;

  /// Posts that came back more than once in this fetch and were merged.
  final int duplicatesRemoved;
}

/// Loads the posts of real accounts from the Confluo server and those of
/// demo accounts from [DemoSource], and merges them by time.
class FeedAggregator {
  FeedAggregator(this._backend, this._demo);

  final Backend _backend;
  final DemoSource _demo;

  /// Throws [BackendUnavailable] when there are real accounts and the server
  /// fails. A single failing platform only adds an [AccountError].
  Future<AggregateResult> fetchAll(List<SocialAccount> accounts) async {
    // The server keeps one account per platform.
    final real = {
      for (final a in accounts)
        if (!a.isDemo) a.platform: a,
    };
    final posts = <Post>[];
    var refreshed = const RefreshResult(inserted: 0, updated: 0, added: 0);

    if (real.isNotEmpty) {
      try {
        refreshed = await _backend.refresh();
        for (final p in await _backend.feed()) {
          if (real[p.platform] case final account?) posts.add(p.withAccount(account.id));
        }
      } on ApiException catch (e) {
        throw BackendUnavailable.from(e);
      }
    }
    final demo = await Future.wait(accounts.where((a) => a.isDemo).map(_demo.fetchFeed));
    posts.addAll(demo.expand((p) => p));

    final merged = merge(posts);
    return AggregateResult(
      posts: merged,
      errors: [
        for (final e in refreshed.errors)
          if (real[e.platform] case final account?) AccountError(account, _toException(e)),
      ],
      fetchedAt: DateTime.now(),
      inserted: refreshed.inserted,
      updated: refreshed.updated,
      added: refreshed.added,
      duplicatesRemoved: posts.length - merged.length,
    );
  }

  static ApiException _toException(PlatformRefreshError e) => ApiException(switch (e.code) {
    'reconnect' => ApiErrorKind.unauthorized,
    'network' => ApiErrorKind.network,
    _ => ApiErrorKind.server,
  }, e.message);

  /// De-duplicates by platform + id and sorts newest first.
  static List<Post> merge(Iterable<Post> posts) {
    final byKey = <String, Post>{for (final p in posts) p.key: p};
    return byKey.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }
}
