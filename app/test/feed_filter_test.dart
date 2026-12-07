import 'package:confluo/models/feed_filter.dart';
import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/backend_client.dart';
import 'package:confluo/services/feed_aggregator.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:confluo/state/accounts_controller.dart';
import 'package:confluo/state/feed_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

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
  text: text,
  title: title,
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

  test('author filter is per platform', () {
    final f = FeedFilter(authorKeys: {post('x', DateTime(2026), author: '@luffy').authorKey});
    expect(f.apply(posts).map((p) => p.id), ['1']);
  });

  test('account and platform filters', () {
    expect(const FeedFilter(accountIds: {'tumblr:1'}).apply(posts).single.id, '2');
    expect(const FeedFilter(platforms: {SocialPlatform.twitch}).apply(posts).map((p) => p.id), ['3', '1']);
  });

  test('text query matches body and author', () {
    expect(const FeedFilter(query: 'weather').apply(posts).single.id, '3');
    expect(const FeedFilter(query: 'ZORO').apply(posts).single.id, '2');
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

  test('platform filter keeps only tumblr', () {
    final f = const FeedFilter(platforms: {SocialPlatform.tumblr});
    expect(f.apply(posts).map((p) => p.platform).toSet(), {SocialPlatform.tumblr});
    expect(f.apply(posts).map((p) => p.id), ['4', '2']);
  });

  test('date range covers the whole last day', () {
    final f = FeedFilter(dateRange: DateTimeRange(start: DateTime(2026, 12, 1), end: DateTime(2026, 12, 3)));
    expect(f.apply(posts).map((p) => p.id), ['3', '2', '1'], reason: 'post 3 is at 23:59 on Dec 3');
  });

  test('text query matches a twitch title', () {
    final vods = [post('v', DateTime(2026, 12, 2), title: 'Sea King cooking stream'), ...posts];
    expect(const FeedFilter(query: 'sea king').apply(vods).single.id, 'v');
  });

  group('with the feed controller', () {
    late FakeBackend backend;
    late FeedController feed;

    setUp(() async {
      backend =
          FakeBackend()
            ..accounts = const [
              LinkedAccount(platform: SocialPlatform.twitch, username: 'crew'),
              LinkedAccount(platform: SocialPlatform.tumblr, username: 'confluo'),
            ]
            ..posts = [
              post('vod:1', DateTime(2026, 12, 5), author: 'SeaChefDaily'),
              post('clip:2', DateTime(2026, 12, 4), author: 'StormWatchLive'),
              post('77', DateTime(2026, 12, 3), author: 'leaf-village-ramen', p: SocialPlatform.tumblr),
            ];
      final accounts = AccountsController(MemoryStore(), backend);
      await accounts.load();
      feed = FeedController(FeedAggregator(backend, DemoSource(latency: Duration.zero)), accounts);
      await feed.refresh();
    });

    test('author tap on a twitch post filters to that channel', () {
      final chef = feed.allPosts.firstWhere((p) => p.authorName == 'SeaChefDaily');
      feed.showOnlyAuthor(chef.authorKey);
      expect(feed.posts.map((p) => p.id), ['vod:1']);
    });

    test('filters survive a refresh', () async {
      feed.setFilter(const FeedFilter(platforms: {SocialPlatform.tumblr}));
      await feed.refresh();
      expect(feed.filter.platforms, {SocialPlatform.tumblr});
      expect(feed.posts.map((p) => p.id), ['77']);
    });
  });
}
