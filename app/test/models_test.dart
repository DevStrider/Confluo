import 'dart:convert';

import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Post.fromJson maps a server FeedPost', () {
    final p = Post.fromJson(
      jsonDecode('''{"id":12,"platform":"tumblr","platformPostId":"771","kind":"photo",
    "author":{"id":"t:abc","name":"luffy-blog","avatarUrl":null},"title":null,"text":null,
    "postUrl":"https://tumblr.com/p/771","createdAt":"2026-12-06T14:03:00.000Z",
    "media":[{"type":"image","url":"https://img/1.jpg","thumbnailUrl":null,"width":1280,"height":960}]}''')
          as Map<String, dynamic>,
    );
    expect(p.platform, SocialPlatform.tumblr);
    expect(p.id, '771');
    expect(p.text, '');
    expect(p.kind, 'photo');
    expect(p.authorName, 'luffy-blog');
    expect(p.permalink, 'https://tumblr.com/p/771');
    expect(p.media.single.type, MediaType.image);
    expect(p.media.single.aspectRatio, 1280 / 960);
    expect(p.createdAt.isUtc, isFalse);
    expect(p.createdAt.toUtc(), DateTime.utc(2026, 12, 6, 14, 3));
    expect(p.key, 'tumblr:771');
    expect(p.hasMetrics, isFalse);
  });

  test('embed media parses with thumbnail', () {
    final m = PostMedia.fromJson({
      'type': 'embed',
      'url': 'https://player.twitch.tv/?video=v1',
      'thumbnailUrl': 'https://thumb/1.jpg',
      'width': 640,
      'height': 360,
    });
    expect(m.type, MediaType.embed);
    expect(m.previewUrl, 'https://thumb/1.jpg');
    expect(m.displayUrl, 'https://thumb/1.jpg');
  });

  test('demo source has both platforms and an embed and a video', () async {
    final demo = DemoSource(latency: Duration.zero);
    final accounts = DemoSource.demoAccounts();
    expect(accounts.map((a) => a.platform), SocialPlatform.values);

    final posts = [for (final a in accounts) ...(await demo.fetchFeed(a)).posts];
    expect(posts.map((p) => p.platform).toSet(), {SocialPlatform.twitch, SocialPlatform.tumblr});
    final media = posts.expand((p) => p.media);
    expect(media.any((m) => m.type == MediaType.embed && m.previewUrl != null), isTrue);
    expect(media.any((m) => m.type == MediaType.video), isTrue);
    expect(posts.any((p) => p.media.length > 1), isTrue, reason: 'a Tumblr photo set');
  });
}
