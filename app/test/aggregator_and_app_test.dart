import 'dart:async';

import 'package:confluo/app.dart';
import 'package:confluo/models/feed_filter.dart';
import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_account.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/backend_client.dart';
import 'package:confluo/services/feed_aggregator.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:confluo/state/accounts_controller.dart';
import 'package:confluo/state/feed_controller.dart';
import 'package:confluo/ui/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_backend.dart';
import 'fakes/memory_store.dart';

const twitch = LinkedAccount(platform: SocialPlatform.twitch, username: 'zoro');
const tumblr = LinkedAccount(platform: SocialPlatform.tumblr, username: 'nami');

final down = ApiException(ApiErrorKind.network, 'Confluo server unreachable.');

SocialAccount acct(SocialPlatform p) => SocialAccount(
  id: '${p.name}:me',
  platform: p,
  handle: 'me',
  displayName: 'Me',
  connectedAt: DateTime(2026),
);

/// A post as the server client returns it.
Post post(SocialPlatform p, String id, int day) => Post(
  id: id,
  platform: p,
  accountId: '${p.name}:server',
  authorName: 'A',
  authorHandle: 'a',
  text: 'post $id',
  createdAt: DateTime(2026, 12, day),
);

RefreshResult refreshed({
  int inserted = 0,
  int updated = 0,
  int added = 0,
  (SocialPlatform, String)? error,
}) => RefreshResult(
  inserted: inserted,
  updated: updated,
  added: added,
  errors: [
    if (error case (final p, final code)) PlatformRefreshError(platform: p, code: code, message: 'boom'),
  ],
);

void main() {
  late FakeBackend backend;
  setUp(() {
    backend =
        FakeBackend()
          ..accounts = [twitch, tumblr]
          ..posts = [
            post(SocialPlatform.tumblr, '3', 3),
            post(SocialPlatform.twitch, '2', 2),
            post(SocialPlatform.tumblr, '1', 1),
          ];
  });

  FeedAggregator aggregator() => FeedAggregator(backend, DemoSource(latency: Duration.zero));

  group('aggregator', () {
    final both = [acct(SocialPlatform.twitch), acct(SocialPlatform.tumblr)];

    test('real accounts load posts from the backend newest first', () async {
      backend.refreshResult = refreshed(inserted: 2, updated: 1, added: 3);
      final r = await aggregator().fetchAll(both);
      expect(r.posts.map((p) => p.key), ['tumblr:3', 'twitch:2', 'tumblr:1']);
      expect((r.inserted, r.updated, r.added), (2, 1, 3));
      expect(r.errors, isEmpty);
      expect(backend.calls, {'refresh': 1, 'feed': 1});
    });

    test('server posts belong to the linked account of their platform', () async {
      final r = await aggregator().fetchAll([acct(SocialPlatform.tumblr)]);
      expect(r.posts.map((p) => (p.key, p.accountId)), [
        ('tumblr:3', 'tumblr:me'),
        ('tumblr:1', 'tumblr:me'),
      ]);
    });

    test('platform error becomes an AccountError for that platform', () async {
      Future<AccountError> errorFor(String code) async {
        backend.refreshResult = refreshed(error: (SocialPlatform.tumblr, code));
        final r = await aggregator().fetchAll(both);
        expect(r.posts, hasLength(3), reason: 'saved posts still load');
        return r.errors.single;
      }

      final reconnect = await errorFor('reconnect');
      expect(reconnect.account.platform, SocialPlatform.tumblr);
      expect(reconnect.needsReconnect, isTrue);
      expect(
        (await errorFor('network')).message,
        'Chakra connection lost: could not reach Tumblr. Check your connection.',
      );
      expect((await errorFor('failed')).message, 'Jutsu failed: boom');
    });

    test('server unreachable throws BackendUnavailable', () {
      backend.errors['refresh'] = down;
      expect(aggregator().fetchAll(both), throwsA(isA<BackendUnavailable>()));
    });

    test('demo accounts still work without the backend', () async {
      final r = await aggregator().fetchAll(DemoSource.demoAccounts());
      expect(r.posts.map((p) => p.platform).toSet(), SocialPlatform.values.toSet());
      expect(backend.calls, isEmpty);
    });
  });

  group('feed controller', () {
    late AccountsController accounts;
    late FeedController feed;

    Future<void> start({bool demo = false}) async {
      accounts = AccountsController(
        MemoryStore(session: 'tok', demo: demo),
        backend,
        launch: (url, _) async => 'confluo://auth?status=ok',
      );
      await accounts.load();
      feed = FeedController(aggregator(), accounts);
    }

    test('refresh summary uses inserted and updated', () async {
      await start();
      backend.refreshResult = refreshed(updated: 5);
      expect((await feed.refresh())!.message, '0 new posts · 5 shadow clones dispelled');
      backend.refreshResult = refreshed(inserted: 2, updated: 5, added: 4);
      expect((await feed.refresh())!.message, '4 new posts · 3 shadow clones dispelled');
    });

    test('demo posts are counted on top of the server counts', () async {
      await start(demo: true);
      final demoPosts =
          [
            for (final a in DemoSource.demoAccounts())
              ...await DemoSource(latency: Duration.zero).fetchFeed(a),
          ].length;
      backend.refreshResult = refreshed(inserted: 3, added: 3);
      final first = (await feed.refresh())!;
      expect((first.newPosts, first.clones), (3 + demoPosts, 0));
      backend.refreshResult = refreshed(updated: 3);
      final second = (await feed.refresh())!;
      expect((second.newPosts, second.clones), (0, 3 + demoPosts));
    });

    test('the account filter finds server posts', () async {
      await start();
      await feed.refresh();
      feed.setFilter(FeedFilter(accountIds: {accounts.connected.first.id}));
      expect(feed.posts.map((p) => p.key), ['twitch:2']);
    });

    test('server unreachable keeps posts and sets offline', () async {
      await start();
      await feed.refresh();
      for (final method in ['refresh', 'feed']) {
        backend.errors[method] = down;
        expect(await feed.refresh(), isNull);
        expect(feed.posts, hasLength(3));
        expect(feed.offline, isTrue);
        expect(
          feed.offlineMessage,
          'Chakra connection lost: Confluo server unreachable. Showing saved posts.',
        );
        backend.errors.clear();
        await feed.refresh();
        expect(feed.offline, isFalse);
      }
    });

    test('another server error is shown too, without claiming saved posts when there are none', () async {
      await start();
      backend.errors['refresh'] = ApiException(ApiErrorKind.server, 'Internal server error.');
      await feed.refresh();
      expect(feed.offlineMessage, 'Jutsu failed on the Confluo server: Internal server error.');
      expect(feed.loading, isFalse);
    });

    test('an account connected during a refresh still gets its posts', () async {
      backend.accounts = [twitch];
      await start();
      backend.refreshGate = Completer();
      final running = feed.refresh();
      backend.accounts = [twitch, tumblr];
      await accounts.connect(SocialPlatform.tumblr);
      backend.refreshGate!.complete();
      await running;
      expect(feed.posts, hasLength(3));
      expect(backend.calls['refresh'], 2);
    });

    test('the last account disconnected during a refresh leaves no posts behind', () async {
      backend.accounts = [twitch];
      await start();
      backend.refreshGate = Completer();
      final running = feed.refresh();
      await accounts.disconnect(accounts.connected.single);
      backend.refreshGate!.complete();
      await running;
      expect(feed.allPosts, isEmpty);
    });

    test('refreshing retries the accounts when the server was down at start', () async {
      backend.errors['ensureSession'] = down;
      await start();
      expect(accounts.connected, isEmpty);
      backend.errors.clear();
      await feed.refresh();
      expect(feed.posts, hasLength(3));
      expect(backend.calls['refresh'], 1);
    });

    test('a reset server database signs the app in again', () async {
      await start();
      await feed.refresh();
      backend
        ..accounts = []
        ..errors['refresh'] = ApiException(ApiErrorKind.unauthorized, 'Not signed in.');
      await feed.refresh();
      expect(accounts.connected, isEmpty);
      expect(feed.allPosts, isEmpty);
      expect(feed.offline, isFalse);
    });
  });

  test('refresh summary counts shadow clones', () {
    expect(const RefreshSummary(newPosts: 12, clones: 0).message, '12 new posts · no shadow clones');
    expect(const RefreshSummary(newPosts: 1, clones: 3).message, '1 new post · 3 shadow clones dispelled');
  });

  Future<void> pumpApp(WidgetTester tester, MemoryStore store) async {
    await tester.pumpWidget(
      ConfluoApp(store: store, backend: backend, demo: DemoSource(latency: Duration.zero)),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Finder logo(SocialPlatform p) => find.byWidgetPredicate((w) => w is PlatformLogo && w.platform == p);

  testWidgets('welcome screen, then demo crew fills the feed', (tester) async {
    backend.accounts = [];
    final store = MemoryStore();
    await pumpApp(tester, store);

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
    expect(logo(SocialPlatform.twitch), findsWidgets);
    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 500));
    expect(logo(SocialPlatform.tumblr), findsWidgets);
  });

  testWidgets('a signed-in user whose server is down at start lands on an offline feed', (tester) async {
    backend.errors['ensureSession'] = down;
    await pumpApp(tester, MemoryStore(session: 'tok'));
    expect(find.text('Try the demo crew'), findsNothing);
    expect(find.text('Confluo server unreachable.'), findsOneWidget);
    expect(find.text('No crew aboard yet'), findsNothing);

    backend.errors.clear();
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('post 3'), findsOneWidget);
  });

  testWidgets('a new user whose server is down still gets the welcome screen', (tester) async {
    backend.errors['ensureSession'] = down;
    await pumpApp(tester, MemoryStore());
    expect(find.text('Try the demo crew'), findsOneWidget);
  });

  testWidgets('a signed-in user sees saved posts, and a banner when the server goes away', (tester) async {
    await pumpApp(tester, MemoryStore(session: 'tok'));
    expect(find.text('post 3'), findsOneWidget);

    backend.errors['refresh'] = down;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Chakra connection lost'), findsOneWidget);
    expect(find.text('post 3'), findsOneWidget);

    backend.errors.clear();
    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('Chakra connection lost'), findsNothing);
  });

  testWidgets('in the feed, swiping photos keeps the tab and scrolling never starts a video', (tester) async {
    Post withMedia(String id, int day, List<PostMedia> media) => Post(
      id: id,
      platform: SocialPlatform.tumblr,
      accountId: 'tumblr:server',
      authorName: 'A',
      authorHandle: 'a',
      text: '',
      media: media,
      createdAt: DateTime(2026, 12, day),
    );
    const photo = PostMedia(url: 'https://img.test/1.jpg', width: 1600, height: 900);
    const video = PostMedia(url: 'https://img.test/1.mp4', type: MediaType.video, width: 1600, height: 900);
    tester.view
      ..physicalSize = const Size(440, 956)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    backend.posts = [
      withMedia('set', 4, const [photo, photo]),
      withMedia('video', 3, const [video]),
      for (var i = 0; i < 5; i++) withMedia('more$i', 2, const [video]),
    ];
    await pumpApp(tester, MemoryStore(session: 'tok'));

    expect(find.text('1/2'), findsOneWidget);
    await tester.fling(find.text('1/2'), const Offset(-250, 0), 1200, warnIfMissed: false);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('2/2'), findsOneWidget);
    expect(find.byTooltip('Filter').hitTestable(), findsOneWidget, reason: 'still on the Feed tab');

    // A started video fails in tests, which would show "Media unavailable".
    final before = find.text('Media unavailable').evaluate().length;
    final play = find.byIcon(Icons.play_arrow_rounded).first;
    final y = tester.getCenter(play).dy;
    await tester.drag(play, const Offset(0, -120));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.getCenter(play).dy, lessThan(y - 50), reason: 'the feed scrolled');
    expect(find.text('Media unavailable').evaluate().length, lessThanOrEqualTo(before));
  });
}
