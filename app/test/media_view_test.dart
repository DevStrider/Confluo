import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/ui/feed/media/media_view.dart';
import 'package:confluo/ui/feed/media/twitch_embed_screen.dart';
import 'package:confluo/ui/feed/post_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

PostMedia image(int n) => PostMedia(url: 'https://img.test/$n.jpg', width: 800, height: 600);

void main() {
  testWidgets('several images use a PageView with a counter', (t) async {
    await t.pumpWidget(host(MediaView(media: [image(1), image(2), image(3), image(4)], permalink: null)));
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('1/4'), findsOneWidget);
  });

  testWidgets('broken image shows media unavailable', (t) async {
    // Network images fail in widget tests (every request answers 400).
    await t.pumpWidget(host(MediaView(media: [image(1)], permalink: 'https://tumblr.com/p/1')));
    await t.pumpAndSettle();
    expect(find.text('Media unavailable'), findsOneWidget);
    expect(find.text('Open original'), findsOneWidget);
  });

  testWidgets('embed shows a play overlay', (t) async {
    await t.pumpWidget(
      host(
        const MediaView(
          media: [PostMedia(url: 'https://player.twitch.tv/?video=v1', type: MediaType.embed)],
          permalink: 'https://www.twitch.tv/videos/1',
        ),
      ),
    );
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('video shows its poster and a play button before it is tapped', (t) async {
    await t.pumpWidget(
      host(
        const MediaView(
          media: [PostMedia(url: 'https://v.test/1.mp4', type: MediaType.video)],
          permalink: null,
        ),
      ),
    );
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });

  testWidgets('twitch card has a purple stripe and title', (t) async {
    final post = Post(
      id: 'vod:1',
      platform: SocialPlatform.twitch,
      accountId: 'twitch:me',
      authorName: 'SeaChefDaily',
      authorHandle: 'SeaChefDaily',
      kind: 'vod',
      title: 'Cooking for the crew',
      text: '',
      createdAt: DateTime(2026, 12, 6),
    );
    await t.pumpWidget(host(PostCard(post: post)));
    expect(find.text('Cooking for the crew'), findsOneWidget);
    final stripe = t
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.border)
        .whereType<Border>()
        .where((b) => b.left.width == 4);
    expect(stripe.single.left.color, SocialPlatform.twitch.brandColor);
  });

  test('twitch embed URL gets parent and autoplay', () {
    final url = Uri.parse(TwitchEmbedScreen.playerUrl('https://clips.twitch.tv/embed?clip=abc'));
    expect(url.queryParameters['clip'], 'abc');
    expect(url.queryParameters['parent'], 'localhost');
    expect(url.queryParameters['autoplay'], 'true');
    expect(TwitchEmbedScreen.canPlay('https://player.twitch.tv/?video=v1'), isTrue);
    expect(TwitchEmbedScreen.canPlay('https://www.youtube.com/watch?v=1'), isFalse);
  });

  testWidgets('a post with nothing to show points to the platform', (t) async {
    final post = Post(
      id: '9',
      platform: SocialPlatform.tumblr,
      accountId: 'tumblr:me',
      authorName: 'harbor-town-news',
      authorHandle: 'harbor-town-news',
      text: '',
      createdAt: DateTime(2026, 12, 6),
      permalink: 'https://tumblr.com/p/9',
    );
    await t.pumpWidget(host(PostCard(post: post)));
    expect(find.textContaining('can only be seen on Tumblr'), findsOneWidget);
  });
}
