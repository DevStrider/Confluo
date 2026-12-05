import '../models/post.dart';
import '../models/social_account.dart';
import '../models/social_platform.dart';
import 'api_client.dart';
import 'sources/bluesky_source.dart';
import 'sources/demo_source.dart';
import 'sources/facebook_source.dart';
import 'sources/instagram_source.dart';
import 'sources/mastodon_source.dart';
import 'sources/social_source.dart';
import 'sources/x_source.dart';

/// Holds one [SocialSource] per platform.
class SourceRegistry {
  SourceRegistry(ApiClient api, {DemoSource? demo})
    : demo = demo ?? DemoSource(),
      _sources = {
        SocialPlatform.facebook: FacebookSource(api),
        SocialPlatform.instagram: InstagramSource(api),
        SocialPlatform.x: XSource(api),
        SocialPlatform.mastodon: MastodonSource(api),
        SocialPlatform.bluesky: BlueskySource(api),
      };

  /// For tests: plug in fake sources.
  SourceRegistry.custom(Map<SocialPlatform, SocialSource> sources, {DemoSource? demo})
    : demo = demo ?? DemoSource(latency: Duration.zero),
      _sources = sources;

  final Map<SocialPlatform, SocialSource> _sources;
  final DemoSource demo;

  SocialSource operator [](SocialPlatform p) => _sources[p]!;
}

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

class AggregateResult {
  const AggregateResult({
    required this.posts,
    required this.errors,
    required this.updatedAccounts,
    required this.fetchedAt,
    this.duplicatesRemoved = 0,
  });

  /// Merged, de-duplicated, newest first.
  final List<Post> posts;
  final List<AccountError> errors;
  final List<SocialAccount> updatedAccounts;
  final DateTime fetchedAt;

  /// Posts that came back more than once in this fetch and were merged.
  final int duplicatesRemoved;
}

/// Fetches every account's feed in parallel and merges them by time.
class FeedAggregator {
  FeedAggregator(this.registry);

  final SourceRegistry registry;

  Future<AggregateResult> fetchAll(List<SocialAccount> accounts, {int perAccount = 30}) async {
    final results = await Future.wait(
      accounts.map((a) async {
        try {
          final r =
              a.isDemo
                  ? await registry.demo.fetchFeed(a, limit: perAccount)
                  : await registry[a.platform].fetchFeed(a, limit: perAccount);
          return (a, r, null);
        } catch (e) {
          return (a, null, AccountError(a, e));
        }
      }),
    );

    final posts = <Post>[];
    final errors = <AccountError>[];
    final updated = <SocialAccount>[];
    for (final (_, result, error) in results) {
      if (error != null) errors.add(error);
      if (result != null) {
        posts.addAll(result.posts);
        if (result.updatedAccount != null) updated.add(result.updatedAccount!);
      }
    }
    final merged = merge(posts);
    return AggregateResult(
      posts: merged,
      errors: errors,
      updatedAccounts: updated,
      fetchedAt: DateTime.now(),
      duplicatesRemoved: posts.length - merged.length,
    );
  }

  /// De-duplicates by platform + id and sorts newest first.
  static List<Post> merge(Iterable<Post> posts) {
    final byKey = <String, Post>{for (final p in posts) p.key: p};
    return byKey.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }
}
