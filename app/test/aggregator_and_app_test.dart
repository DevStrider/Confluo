import 'package:confluo/app.dart';
import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_account.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/account_store.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/feed_aggregator.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:confluo/state/feed_controller.dart';
import 'package:material_ui/material_ui.dart';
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
  test('merge removes duplicates and sorts newest first', () {
    final merged = FeedAggregator.merge([
      post(SocialPlatform.twitch, '1', 1),
      post(SocialPlatform.tumblr, '2', 3),
      post(SocialPlatform.twitch, '1', 1),
    ]);
    expect(merged.map((p) => p.key), ['tumblr:2', 'twitch:1']);
  });

  test('demo accounts load through the aggregator', () async {
    final r = await FeedAggregator(
      SourceRegistry(demo: DemoSource(latency: Duration.zero)),
    ).fetchAll(DemoSource.demoAccounts());
    expect(r.errors, isEmpty);
    expect(r.posts.map((p) => p.platform).toSet(), SocialPlatform.values.toSet());
  });

  test('network errors read as a lost chakra connection, others as a failed jutsu', () {
    final a = acct(SocialPlatform.twitch);
    expect(
      AccountError(a, ApiException(ApiErrorKind.network, 'offline')).message,
      'Chakra connection lost: could not reach Twitch. Check your connection.',
    );
    expect(AccountError(a, ApiException(ApiErrorKind.server, 'boom')).message, 'Jutsu failed on Twitch: boom');
  });

  test('refresh summary counts shadow clones', () {
    expect(const RefreshSummary(newPosts: 12, clones: 0).message, '12 new posts · no shadow clones');
    expect(const RefreshSummary(newPosts: 1, clones: 3).message, '1 new post · 3 shadow clones dispelled');
  });

  testWidgets('welcome screen, then demo crew fills the feed', (tester) async {
    final store = MemoryStore();
    await tester.pumpWidget(
      ConfluoApp(
        store: store,
        registry: SourceRegistry(demo: DemoSource(latency: Duration.zero)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Try the demo crew'), findsOneWidget);
    // The welcome screen scrolls on short screens like the 800x600 test view.
    await tester.ensureVisible(find.text('Try the demo crew'));
    await tester.pump();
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
