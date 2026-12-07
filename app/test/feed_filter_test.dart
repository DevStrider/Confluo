import 'package:confluo/app.dart';
import 'package:confluo/models/feed_filter.dart';
import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/backend_client.dart';
import 'package:confluo/services/feed_aggregator.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:confluo/state/accounts_controller.dart';
import 'package:confluo/state/feed_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes/fake_backend.dart';
import 'fakes/memory_store.dart';

Post post(
  String id,
  DateTime at, {
  String author = '@a',
  SocialPlatform p = SocialPlatform.twitch,
  String account = 'twitch:1',
  String text = '',
  String? title,
}) => Post(
  id: id,
  platform: p,
  accountId: account,
  authorName: author,
  authorHandle: author,
  title: title,
  text: text,
  createdAt: at,
);

void main() {
  final posts = [
    post('1', DateTime(2026, 12, 1, 10), author: '@luffy'),
    post('2', DateTime(2026, 12, 3, 9), author: '@zoro', p: SocialPlatform.tumblr, account: 'tumblr:1'),
    post('3', DateTime(2026, 12, 3, 23, 59), author: '@nami', text: 'Weather report'),
    post('4', DateTime(2026, 12, 5, 8), author: '@luffy', p: SocialPlatform.tumblr, account: 'tumblr:2'),
  ];

  test('empty filter keeps everything, newest first', () {
    expect(FeedFilter.empty.apply(posts).map((p) => p.id), ['4', '3', '2', '1']);
  });

  test('oldest first reverses the order', () {
    const f = FeedFilter(sort: SortOrder.oldestFirst);
    expect(f.apply(posts).map((p) => p.id), ['1', '2', '3', '4']);
  });

  test('date range includes the whole end day', () {
    final f = FeedFilter(dateRange: DateTimeRange(start: DateTime(2026, 12, 3), end: DateTime(2026, 12, 3)));
    expect(f.apply(posts).map((p) => p.id), ['3', '2']);
  });

  test('date range covers the whole last day, also when the clocks go back', () {
    // Egypt's last Thursday of October has 25 hours. Elsewhere it is a normal day.
    final day = DateTime(2026, 10, 29);
    final f = FeedFilter(dateRange: DateTimeRange(start: day, end: day));
    final lastMinute = DateTime(2026, 10, 30).subtract(const Duration(minutes: 1));
    expect(f.matches(post('in', day)), isTrue);
    expect(f.matches(post('in', lastMinute)), isTrue);
    expect(f.matches(post('out', DateTime(2026, 10, 30))), isFalse);
  });

  test('author filter is per platform', () {
    final f = FeedFilter(authorKeys: {post('x', DateTime(2026), author: '@luffy').authorKey});
    expect(f.apply(posts).map((p) => p.id), ['1']);
  });

  test('account and platform filters', () {
    expect(const FeedFilter(accountIds: {'tumblr:1'}).apply(posts).single.id, '2');
    expect(const FeedFilter(platforms: {SocialPlatform.tumblr}).apply(posts).map((p) => p.id), ['4', '2']);
  });

  test('text query matches body and author', () {
    expect(const FeedFilter(query: 'weather').apply(posts).single.id, '3');
    expect(const FeedFilter(query: 'ZORO').apply(posts).single.id, '2');
  });

  test('text query matches a Twitch title', () {
    final p = post('5', DateTime(2026), title: 'Elden Ring speedrun');
    expect(const FeedFilter(query: 'elden ring').matches(p), isTrue);
    expect(const FeedFilter(query: 'minecraft').matches(p), isFalse);
  });

  test('activeCount counts each kind once', () {
    final f = FeedFilter(
      dateRange: DateTimeRange(start: DateTime(2026), end: DateTime(2026, 2)),
      authorKeys: const {'a', 'b'},
      query: 'x',
    );
    expect(f.activeCount, 3);
    expect(f.copyWith(clearDateRange: true).activeCount, 2);
  });

  group('with posts from the server', () {
    final backend =
        FakeBackend()
          ..accounts = const [
            LinkedAccount(platform: SocialPlatform.twitch, username: 'me'),
            LinkedAccount(platform: SocialPlatform.tumblr, username: 'me'),
          ]
          ..posts = [
            post('t2', DateTime(2026, 12, 5), author: 'nami', p: SocialPlatform.tumblr, text: 'tumblr nami'),
            post('w2', DateTime(2026, 12, 4), author: 'zoro', text: 'twitch zoro'),
            post('w1', DateTime(2026, 12, 3), author: 'nami', text: 'twitch nami'),
          ];

    test('filters survive a refresh', () async {
      final accounts = AccountsController(MemoryStore(session: 'tok'), backend);
      await accounts.load();
      final feed = FeedController(FeedAggregator(backend, DemoSource(latency: Duration.zero)), accounts);
      await feed.refresh();
      feed.setFilter(
        FeedFilter(
          platforms: const {SocialPlatform.twitch},
          accountIds: const {'twitch:me'},
          authorKeys: const {'twitch:nami'},
          dateRange: DateTimeRange(start: DateTime(2026, 12), end: DateTime(2026, 12, 4)),
          query: 'nami',
          sort: SortOrder.oldestFirst,
        ),
      );
      final filter = feed.filter;
      expect(feed.posts.map((p) => p.id), ['w1']);
      await feed.refresh();
      expect(feed.filter, same(filter));
      expect(feed.posts.map((p) => p.id), ['w1']);
    });

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> pumpFeed(WidgetTester t) async {
      t.view
        ..physicalSize = const Size(440, 956)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ConfluoApp(store: MemoryStore(session: 'tok'), backend: backend));
      await settle(t);
      expect(find.textContaining(RegExp('^(twitch|tumblr) ')), findsNWidgets(3));
    }

    testWidgets('platform filter keeps only tumblr', (t) async {
      await pumpFeed(t);
      await t.tap(find.byTooltip('Filter'));
      await settle(t);
      await t.tap(find.widgetWithText(FilterChip, 'Tumblr'));
      await t.pump();
      await t.tap(find.text('Show 1 post'));
      await settle(t);
      expect(find.text('tumblr nami'), findsOneWidget);
      expect(find.textContaining(RegExp('^twitch ')), findsNothing);
    });

    testWidgets('author tap on a twitch post filters to that channel', (t) async {
      await pumpFeed(t);
      await t.tap(find.text('nami').last);
      await settle(t);
      expect(find.text('twitch nami'), findsOneWidget);
      expect(find.text('twitch zoro'), findsNothing);
      expect(find.text('tumblr nami'), findsNothing, reason: 'same name, other platform');
    });
  });
}
