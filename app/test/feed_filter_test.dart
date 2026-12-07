import 'package:confluo/models/feed_filter.dart';
import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Post post(
  String id,
  DateTime at, {
  String author = '@a',
  SocialPlatform p = SocialPlatform.twitch,
  String account = 'twitch:1',
  String text = '',
}) => Post(
  id: id,
  platform: p,
  accountId: account,
  authorName: author,
  authorHandle: author,
  text: text,
  createdAt: at,
);

void main() {
  final posts = [
    post('1', DateTime(2026, 12, 1, 10), author: '@luffy'),
    post('2', DateTime(2026, 12, 3, 9), author: '@zoro', p: SocialPlatform.tumblr, account: 'tumblr:1'),
    post('3', DateTime(2026, 12, 3, 23, 59), author: '@nami', text: 'Weather report'),
    post(
      '4',
      DateTime(2026, 12, 5, 8),
      author: '@luffy',
      p: SocialPlatform.tumblr,
      account: 'tumblr:2',
    ),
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
}
