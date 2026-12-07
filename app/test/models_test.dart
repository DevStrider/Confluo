import 'dart:convert';

import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> json(String s) => jsonDecode(s) as Map<String, dynamic>;

Future<List<Post>> demoPosts() async {
  final source = DemoSource(latency: Duration.zero);
  return [for (final a in DemoSource.demoAccounts()) ...await source.fetchFeed(a)];
}

void main() {
  test('Post.fromJson maps a server FeedPost', () {
    final p = Post.fromJson(
      json(
        '''{"id":12,"platform":"tumblr","platformPostId":"771","kind":"photo",
        "author":{"id":"t:abc","name":"luffy-blog","avatarUrl":null},"title":null,"text":null,
        "postUrl":"https://tumblr.com/p/771","createdAt":"2026-12-06T14:03:00.000Z",
        "media":[{"type":"image","url":"https://img/1.jpg","thumbnailUrl":null,"width":1280,"height":960}]}''',
      ),
    );
    expect(p.platform, SocialPlatform.tumblr);
    expect(p.id, '771');
    expect(p.key, 'tumblr:771');
    expect(p.accountId, 'tumblr:server');
    expect(p.kind, 'photo');
    expect(p.title, isNull);
    expect(p.text, '');
    expect(p.authorName, 'luffy-blog');
    expect(p.authorHandle, 'luffy-blog');
    expect(p.authorAvatarUrl, isNull);
    expect(p.permalink, 'https://tumblr.com/p/771');
    expect(p.createdAt.isUtc, isFalse);
    expect(p.createdAt.toUtc(), DateTime.utc(2026, 12, 6, 14, 3));
    expect(p.likeCount, isNull);
    expect(p.media.single.type, MediaType.image);
    expect(p.media.single.displayUrl, 'https://img/1.jpg');
    expect((p.media.single.width, p.media.single.height), (1280, 960));
  });

  test('embed media parses with thumbnail', () {
    final m = PostMedia.fromJson(
      json('''{"type":"embed","url":"https://player.twitch.tv/?video=v1",
        "thumbnailUrl":"https://img/t.jpg","width":null,"height":null}'''),
    );
    expect(m.type, MediaType.embed);
    expect(m.url, 'https://player.twitch.tv/?video=v1');
    expect(m.previewUrl, 'https://img/t.jpg');
    expect(m.width, isNull);
  });

  test('there is one demo account per platform', () {
    expect(
      {for (final a in DemoSource.demoAccounts()) a.platform: a.handle},
      {SocialPlatform.twitch: '@confluo_crew', SocialPlatform.tumblr: 'confluo'},
    );
  });

  test('demo source shows every kind of post the server can send', () async {
    final posts = await demoPosts();
    Set<String> kinds(SocialPlatform p) => {
      for (final post in posts)
        if (post.platform == p) post.kind,
    };
    expect(kinds(SocialPlatform.twitch), {'vod', 'clip'});
    expect(kinds(SocialPlatform.tumblr), {'photo', 'video', 'text'});
    expect(posts.any((p) => p.media.length > 1), isTrue, reason: 'a photo set');

    for (final p in posts.where((p) => p.platform == SocialPlatform.twitch)) {
      expect(p.title, isNotEmpty);
      expect(p.media.single.type, MediaType.embed);
      expect(p.media.single.previewUrl, isNotNull);
    }
    final video = posts.firstWhere((p) => p.kind == 'video').media.single;
    expect(video.type, MediaType.video);
  });

  test('loading the demo twice gives the same posts', () async {
    final first = (await demoPosts()).map((p) => p.key).toList();
    expect((await demoPosts()).map((p) => p.key), first);
    expect(first.toSet().length, first.length, reason: 'no duplicate ids');
  });
}
