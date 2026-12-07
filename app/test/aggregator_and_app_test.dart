import 'package:confluo/app.dart';
import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_account.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/backend_client.dart';
import 'package:confluo/services/feed_aggregator.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:confluo/state/accounts_controller.dart';
import 'package:confluo/state/feed_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_backend.dart';
import 'fakes/memory_store.dart';

SocialAccount acct(SocialPlatform p) => SocialAccount(
  id: '${p.name}:me',
  platform: p,
  handle: 'me',
  displayName: 'Me',
  connectedAt: DateTime(2026),
);

Post post(SocialPlatform p, String id, int day) => Post(
  id: id,
  platform: p,
  accountId: '${p.name}:server',
  authorName: 'A',
  authorHandle: 'a',
  text: 'post $id',
  createdAt: DateTime(2026, 12, day),
);

FeedAggregator aggregator(FakeBackend b) => FeedAggregator(b, DemoSource(latency: Duration.zero));

void main() {
  test('merge removes duplicates and sorts newest first', () {
    final merged = FeedAggregator.merge([
      post(SocialPlatform.twitch, '1', 1),
      post(SocialPlatform.tumblr, '2', 3),
      post(SocialPlatform.twitch, '1', 1),
    ]);
    expect(merged.map((p) => p.key), ['tumblr:2', 'twitch:1']);
  });

  test('real accounts load posts from the backend newest first', () async {
    final b =
        FakeBackend()
          ..posts = [post(SocialPlatform.twitch, '1', 1), post(SocialPlatform.tumblr, '2', 3)]
          ..refreshResult = const RefreshResult(inserted: 2, updated: 0, added: 2);
    final r = await aggregator(b).fetchAll([acct(SocialPlatform.twitch), acct(SocialPlatform.tumblr)]);
    expect(b.refreshCalls, 1);
    expect(r.posts.map((p) => p.key), ['tumblr:2', 'twitch:1']);
    expect(r.posts.last.accountId, 'twitch:me', reason: 'posts belong to the linked account');
    expect((r.inserted, r.updated, r.added), (2, 0, 2));
  });

  test('platform error becomes an AccountError for that platform', () async {
    final b =
        FakeBackend()
          ..posts = [post(SocialPlatform.twitch, '1', 1)]
          ..refreshResult = const RefreshResult(
            inserted: 1,
            updated: 0,
            added: 1,
            errors: [
              PlatformRefreshError(
                platform: SocialPlatform.tumblr,
                code: 'reconnect',
                message: 'Tumblr login expired. Please reconnect.',
              ),
            ],
          );
    final r = await aggregator(b).fetchAll([acct(SocialPlatform.twitch), acct(SocialPlatform.tumblr)]);
    expect(r.errors.single.account.platform, SocialPlatform.tumblr);
    expect(r.errors.single.needsReconnect, isTrue);
    expect(r.posts.single.platform, SocialPlatform.twitch);
  });

  test('server unreachable becomes BackendUnavailable', () async {
    final b = FakeBackend()..refreshError = ApiException(ApiErrorKind.network, 'Confluo server unreachable.');
    expect(() => aggregator(b).fetchAll([acct(SocialPlatform.twitch)]), throwsA(isA<BackendUnavailable>()));
  });

  test('demo accounts still work without the backend', () async {
    final b = FakeBackend()..refreshError = ApiException(ApiErrorKind.network, 'down');
    final r = await aggregator(b).fetchAll(DemoSource.demoAccounts());
    expect(b.refreshCalls, 0);
    expect(r.errors, isEmpty);
    expect(r.posts.map((p) => p.platform).toSet(), SocialPlatform.values.toSet());
  });

  group('FeedController', () {
    late FakeBackend b;
    late AccountsController accounts;
    late FeedController feed;

    setUp(() async {
      b =
          FakeBackend()
            ..accounts = [const LinkedAccount(platform: SocialPlatform.twitch, username: 'me')]
            ..posts = [
              post(SocialPlatform.twitch, '1', 1),
              post(SocialPlatform.twitch, '2', 2),
              post(SocialPlatform.twitch, '3', 3),
            ]
            ..refreshResult = const RefreshResult(inserted: 3, updated: 0, added: 3);
      accounts = AccountsController(MemoryStore(), b);
      await accounts.load();
      feed = FeedController(aggregator(b), accounts);
    });

    test('refresh summary uses inserted and updated', () async {
      expect((await feed.refresh())!.message, '3 new posts · no shadow clones');
      b.refreshResult = const RefreshResult(inserted: 0, updated: 3, added: 0);
      expect((await feed.refresh())!.message, '0 new posts · 3 shadow clones dispelled');
      expect(feed.allPosts, hasLength(3));
    });

    test('server unreachable keeps posts and sets offline', () async {
      await feed.refresh();
      b.refreshError = ApiException(ApiErrorKind.network, 'Confluo server unreachable.');
      expect(await feed.refresh(), isNull);
      expect(feed.posts, hasLength(3));
      expect(feed.offline, isTrue);
      expect(feed.offlineMessage, contains('Chakra connection lost'));

      b.refreshError = null;
      await feed.refresh();
      expect(feed.offline, isFalse);
    });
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
      ConfluoApp(store: store, backend: FakeBackend(), demo: DemoSource(latency: Duration.zero)),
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
