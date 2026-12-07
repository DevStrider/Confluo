import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/ui/feed/media/media_view.dart';
import 'package:confluo/ui/feed/media/twitch_embed_screen.dart';
import 'package:confluo/ui/feed/post_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// The test binding answers every HTTP request with 400, so images are broken.
const image = PostMedia(url: 'https://img.test/1.jpg', width: 800, height: 600);
const video = PostMedia(
  url: 'https://img.test/1.mp4',
  type: MediaType.video,
  previewUrl: 'https://img.test/poster.jpg',
);
const embed = PostMedia(url: 'https://player.twitch.tv/?video=v1', type: MediaType.embed);

Widget view(List<PostMedia> media, {bool expanded = false}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: MediaView(media: media, permalink: 'https://post.test', expanded: expanded),
    ),
  ),
);

void main() {
  final play = find.byIcon(Icons.play_arrow_rounded);

  testWidgets('several images use a PageView with a counter', (t) async {
    await t.pumpWidget(view(const [image, image, image]));
    expect(find.text('1/3'), findsOneWidget);
    await t.fling(find.byType(PageView), const Offset(-400, 0), 1500);
    await t.pumpAndSettle();
    expect(find.text('2/3'), findsOneWidget);
  });

  testWidgets('a photo set can contain a video', (t) async {
    await t.pumpWidget(view(const [image, video]));
    expect(play, findsNothing);
    await t.fling(find.byType(PageView), const Offset(-400, 0), 1500);
    await t.pumpAndSettle();
    expect(play, findsOneWidget);
  });

  testWidgets('one image has no PageView', (t) async {
    await t.pumpWidget(view(const [image]));
    expect(find.byType(PageView), findsNothing);
  });

  testWidgets('broken image shows media unavailable', (t) async {
    await t.pumpWidget(view(const [image]));
    await t.pumpAndSettle();
    expect(find.text('Media unavailable'), findsOneWidget);
    expect(find.text('Open original'), findsOneWidget);
  });

  testWidgets('embed shows a play overlay, also without a thumbnail', (t) async {
    await t.pumpWidget(view(const [embed]));
    await t.pumpAndSettle();
    expect(play, findsOneWidget);
    expect(find.text('Media unavailable'), findsNothing);
  });

  testWidgets('a video that cannot be loaded shows media unavailable', (t) async {
    // Tests have no video player, so starting one fails like a dead link.
    await t.pumpWidget(view(const [video]));
    await t.pumpAndSettle();
    expect(find.text('Media unavailable'), findsNothing, reason: 'a dead poster alone is fine');
    await t.tap(play);
    await t.pumpAndSettle();
    expect(find.text('Media unavailable'), findsOneWidget);
  });

  testWidgets('a tall photo is cut in the feed and whole in the post', (t) async {
    const tall = PostMedia(url: 'https://img.test/tall.jpg', width: 500, height: 2000);
    double ratio() => t.widget<AspectRatio>(find.byType(AspectRatio).first).aspectRatio;
    await t.pumpWidget(view(const [tall]));
    expect(ratio(), 0.8);
    await t.pumpWidget(view(const [tall], expanded: true));
    expect(ratio(), 0.25);
  });

  testWidgets('twitch card has a purple stripe and title', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PostCard(
            post: Post(
              id: '1',
              platform: SocialPlatform.twitch,
              accountId: 'twitch:me',
              authorName: 'zoro',
              authorHandle: 'zoro',
              title: 'Three swords, one stream',
              text: '',
              createdAt: DateTime(2026, 12, 6),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Three swords, one stream'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).border?.isUniform == false &&
            ((w.decoration! as BoxDecoration).border! as Border).left ==
                const BorderSide(color: Color(0xFF9146FF), width: 4),
      ),
      findsOneWidget,
    );
  });

  test('only Twitch player links open in the Twitch player', () {
    expect(isTwitchPlayer('https://player.twitch.tv/?video=v1'), isTrue);
    expect(isTwitchPlayer('https://clips.twitch.tv/embed?clip=A'), isTrue);
    expect(isTwitchPlayer('https://www.youtube.com/watch?v=1'), isFalse);
    expect(isTwitchPlayer('https://player.twitch.tv.evil.test/?video=v1'), isFalse);
  });

  test('the Twitch page embeds the player with parent and autoplay', () {
    final html = twitchPlayerHtml('https://clips.twitch.tv/embed?clip=A"b', parent: 'localhost');
    expect(
      html,
      contains('src="https://clips.twitch.tv/embed?clip=A%22b&amp;parent=localhost&amp;autoplay=true"'),
    );
  });
}
