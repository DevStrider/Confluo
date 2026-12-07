import 'package:confluo/models/post.dart';
import 'package:confluo/models/social_platform.dart';
import 'package:confluo/ui/feed/post_card.dart';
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
}
