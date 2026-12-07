import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/ui/feed/post_card.dart';
import 'package:confluo/ui/widgets/common.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget card({List<PostMedia> media = const [], int? likes}) => MaterialApp(
  home: Scaffold(
    body: PostCard(
      post: Post(
        id: '1',
        platform: SocialPlatform.twitch,
        accountId: 'twitch:server',
        authorName: 'luffy',
        authorHandle: 'luffy',
        text: 'Set sail',
        media: media,
        createdAt: DateTime(2026, 12, 6),
        likeCount: likes,
      ),
    ),
  ),
);

void main() {
  final heart = find.byIcon(Icons.favorite_border_rounded);
  final play = find.byIcon(Icons.play_arrow_rounded);

  testWidgets('a post without any counts has no metrics row', (t) async {
    await t.pumpWidget(card());
    expect(find.text('Set sail'), findsOneWidget);
    expect(heart, findsNothing);
  });

  testWidgets('a post with one known count keeps the metrics row', (t) async {
    await t.pumpWidget(card(likes: 5));
    expect(heart, findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('an embed gets a play button, a photo does not', (t) async {
    const image = 'https://img.test/1.jpg';
    await t.pumpWidget(
      card(
        media: const [
          PostMedia(url: 'https://player.twitch.tv/?video=v1', type: MediaType.embed, previewUrl: image),
        ],
      ),
    );
    expect(play, findsOneWidget);
    await t.pumpWidget(card(media: const [PostMedia(url: image)]));
    expect(play, findsNothing);
  });

  testWidgets('the line under the name says what the post is and never repeats the name', (t) async {
    Future<void> expectLine(String kind, String handle, String line) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PostCard(
              post: Post(
                id: '1',
                platform: SocialPlatform.twitch,
                accountId: 'twitch:me',
                kind: kind,
                authorName: 'Luffy',
                authorHandle: handle,
                text: '',
                createdAt: DateTime.now().subtract(const Duration(hours: 5, minutes: 1)),
              ),
            ),
          ),
        ),
      );
      expect(find.text(line), findsOneWidget);
    }

    await expectLine('vod', 'Luffy', 'Stream · 5h');
    await expectLine('clip', 'luffy', 'Clip · 5h');
    await expectLine('photo', 'Luffy', '5h');
    await expectLine('vod', '@strawhat', '@strawhat · Stream · 5h');
  });

  testWidgets('a post shows its platform logo in the platform colour', (t) async {
    await t.pumpWidget(card());
    final logo = t.widget<PlatformLogo>(find.byType(PlatformLogo));
    expect(logo.platform, SocialPlatform.twitch);
    final svg = t.widget<SvgPicture>(find.byType(SvgPicture));
    expect(svg.colorFilter, const ColorFilter.mode(Color(0xFF9146FF), BlendMode.srcIn));
    expect(find.bySemanticsLabel(RegExp('Twitch')), findsWidgets);
  });

  testWidgets('a post with nothing to show says where to see it', (t) async {
    Widget blank(String text) => MaterialApp(
      home: Scaffold(
        body: PostCard(
          post: Post(
            id: '1',
            platform: SocialPlatform.tumblr,
            accountId: 'tumblr:me',
            authorName: 'luffy',
            authorHandle: 'luffy',
            text: text,
            createdAt: DateTime(2026, 12, 6),
          ),
        ),
      ),
    );
    final hint = find.text('This post can only be seen on Tumblr. Tap the arrow to open it.');
    await t.pumpWidget(blank(''));
    expect(hint, findsOneWidget);
    await t.pumpWidget(blank('Set sail'));
    expect(hint, findsNothing);
  });
}
