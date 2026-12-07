import 'package:confluo/app.dart';
import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_account.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/account_store.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/feed_aggregator.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:confluo/services/sources/social_source.dart';
import 'package:confluo/state/feed_controller.dart';
import 'package:confluo/ui/accounts/connect_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  FakeSource(this.result);

  final Future<FeedResult> Function() result;

  @override
  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30}) => result();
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
  test('aggregator merges by time and removes duplicates', () async {
    final registry = SourceRegistry.custom({
      SocialPlatform.twitch: FakeSource(
        () async => FeedResult([post(SocialPlatform.twitch, '1', 1), post(SocialPlatform.twitch, '1', 1)]),
      ),
      SocialPlatform.tumblr: FakeSource(() async => FeedResult([post(SocialPlatform.tumblr, '2', 3)])),
    });

    final r = await FeedAggregator(
      registry,
    ).fetchAll([acct(SocialPlatform.twitch), acct(SocialPlatform.tumblr)]);

    expect(r.posts.map((p) => p.key), ['tumblr:2', 'twitch:1']);
    expect(r.errors, isEmpty);
    expect(r.duplicatesRemoved, 1);
  });

  test('one platform failing keeps the other', () async {
    final registry = SourceRegistry.custom({
      SocialPlatform.twitch: FakeSource(() async => FeedResult([post(SocialPlatform.twitch, '1', 1)])),
      SocialPlatform.tumblr: FakeSource(
        () async => throw ApiException(ApiErrorKind.unauthorized, 'expired', statusCode: 401),
      ),
    });

    final r = await FeedAggregator(
      registry,
    ).fetchAll([acct(SocialPlatform.twitch), acct(SocialPlatform.tumblr)]);

    expect(r.posts.single.key, 'twitch:1');
    expect(r.errors.single.account.platform, SocialPlatform.tumblr);
    expect(r.errors.single.needsReconnect, isTrue);
  });

  test('network errors read as a lost chakra connection, others as a failed jutsu', () {
    final a = acct(SocialPlatform.twitch);
    expect(
      AccountError(a, ApiException(ApiErrorKind.network, 'offline')).message,
      'Chakra connection lost: could not reach Twitch. Check your connection.',
    );
    expect(
      AccountError(a, ApiException(ApiErrorKind.server, 'boom')).message,
      'Jutsu failed on Twitch: boom',
    );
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
        registry: SourceRegistry.custom(const {}, demo: DemoSource(latency: Duration.zero)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Twitch and Tumblr in one timeline'), findsOneWidget);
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
    // The two newest demo posts, one from each platform.
    expect(find.text('TW'), findsWidgets);
    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('TB'), findsWidgets);
  });

  for (final p in SocialPlatform.values) {
    testWidgets('the connect sheet for ${p.label} opens', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(onPressed: () => showConnectSheet(c, p), child: const Text('open')),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Log in with ${p.label}'), findsOneWidget);
    });
  }
}
