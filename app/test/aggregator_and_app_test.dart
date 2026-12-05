import 'package:confluo/app.dart';
import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_account.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/account_store.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/feed_aggregator.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:confluo/services/sources/social_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory store so tests don't touch the keychain.
class MemoryStore extends AccountStore {
  MemoryStore({this.demo = false});

  bool demo;
  List<SocialAccount> accounts = [];

  @override
  Future<List<SocialAccount>> load() async => accounts;
  @override
  Future<void> save(List<SocialAccount> a) async => accounts = [...a];
  @override
  Future<void> deleteSecrets(String accountId) async {}
  @override
  Future<bool> loadDemoMode() async => demo;
  @override
  Future<void> saveDemoMode(bool value) async => demo = value;
  @override
  Future<void> clearAll() async {
    accounts = [];
    demo = false;
  }
}

class FakeSource implements SocialSource {
  FakeSource(this.platform, this.result);

  @override
  final SocialPlatform platform;
  final Future<FeedResult> Function(SocialAccount) result;

  @override
  bool get oauthAvailable => false;
  @override
  String get oauthHint => '';
  @override
  List<CredentialField> get manualFields => const [];
  @override
  String get manualHelp => '';
  @override
  Future<SocialAccount> connectWithOAuth({String? instanceUrl}) => throw UnimplementedError();
  @override
  Future<SocialAccount> connectManually(ManualCredentials credentials) => throw UnimplementedError();
  @override
  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30}) => result(account);
}

SocialAccount acct(SocialPlatform p) => SocialAccount(
  id: '${p.name}:1',
  platform: p,
  handle: '@me',
  displayName: 'Me',
  connectedAt: DateTime(2026),
);

Post post(SocialPlatform p, String id, int day) => Post(
  id: id,
  platform: p,
  accountId: '${p.name}:1',
  authorName: 'A',
  authorHandle: '@a',
  text: 'post $id',
  createdAt: DateTime(2026, 12, day),
);

void main() {
  test('aggregator merges by time, removes duplicates, isolates failures', () async {
    final registry = SourceRegistry.custom({
      SocialPlatform.x: FakeSource(
        SocialPlatform.x,
        (_) async => FeedResult([post(SocialPlatform.x, '1', 1), post(SocialPlatform.x, '1', 1)]),
      ),
      SocialPlatform.mastodon: FakeSource(
        SocialPlatform.mastodon,
        (_) async => FeedResult([post(SocialPlatform.mastodon, '2', 3)]),
      ),
      SocialPlatform.facebook: FakeSource(
        SocialPlatform.facebook,
        (_) async => throw ApiException(ApiErrorKind.unauthorized, 'expired', statusCode: 401),
      ),
    });

    final r = await FeedAggregator(
      registry,
    ).fetchAll([acct(SocialPlatform.x), acct(SocialPlatform.mastodon), acct(SocialPlatform.facebook)]);

    expect(r.posts.map((p) => p.key), ['mastodon:2', 'x:1']);
    expect(r.errors.single.account.platform, SocialPlatform.facebook);
    expect(r.errors.single.needsReconnect, isTrue);
  });

  testWidgets('welcome screen, then demo crew fills the feed', (tester) async {
    final store = MemoryStore();
    await tester.pumpWidget(
      ConfluoApp(
        store: store,
        registry: SourceRegistry.custom(const {}, demo: DemoSource(latency: Duration.zero)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Try the demo crew'), findsOneWidget);
    await tester.tap(find.text('Try the demo crew'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(store.demo, isTrue);
    expect(find.text('Feed'), findsOneWidget);
    expect(find.text('Crew'), findsOneWidget);
    expect(find.byType(Card), findsWidgets);
  });
}
