import 'dart:math';

import '../../models/post.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';
import 'social_source.dart';

/// Offline sample data so the whole app (merge, sort, filters) can be shown
/// without API keys. One demo account per platform.
class DemoSource {
  DemoSource({this.latency = const Duration(milliseconds: 600)});

  final Duration latency;

  static List<SocialAccount> demoAccounts() => [
        for (final p in SocialPlatform.values)
          SocialAccount(
            id: SocialAccount.makeId(p, 'demo'),
            platform: p,
            handle: switch (p) {
              SocialPlatform.facebook => 'Confluo Crew',
              SocialPlatform.instagram => '@confluo.crew',
              SocialPlatform.x => '@confluo_crew',
              SocialPlatform.mastodon => '@crew@mastodon.social',
              SocialPlatform.bluesky => '@confluo.bsky.social',
            },
            displayName: 'Confluo Crew',
            isDemo: true,
            connectedAt: DateTime.now(),
          ),
      ];

  static const _authors = [
    ('Grand Line Gazette', 'grandline_gazette'),
    ('Sea Chef Daily', 'seachef'),
    ('Thousand Waves Travel', 'thousandwaves'),
    ('Compass & Map Co.', 'compassmap'),
    ('Leaf Village Ramen', 'leaframen'),
    ('Shinobi Study Group', 'shinobi_study'),
    ('Kunai Coding Club', 'kunaicode'),
    ('Harbor Town News', 'harbortown'),
    ('Storm Watch', 'stormwatch'),
    ('Treasure Hunters Guild', 'treasureguild'),
  ];

  static const _texts = [
    'Calm seas this morning. Perfect day to set sail for the next island.',
    'New recipe: grilled sea king skewers with citrus glaze. Crew approved!',
    'Our navigator mapped three new currents this week. Charts are up on the site.',
    'Reminder: networks lab report is due Tuesday. Bring your packet captures!',
    'Training arc update: 1,000 kunai throws done, 9,000 to go.',
    'Ramen tasting night was a success. The miso broth won by a landslide.',
    'Storm warning for the eastern sea lanes this evening. Stay in port.',
    'Found an old log pose at the market. It still points somewhere...',
    'Group study session tonight: OAuth 2.0, PKCE and why tokens never go in URLs.',
    'Sunset from the crow\'s nest. No filter needed.',
    'We just shipped dark-water mode for our tide tracker app.',
    'Throwback to the festival fireworks over the harbor.',
    'Hot take: the best feed is the one that merges all your feeds.',
    'Wave height 2.3 m, wind NE 14 kn. Surf\'s up, sailors.',
    'Scroll of the day: rules matter, but never leave a crewmate behind.',
  ];

  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30}) async {
    await Future<void>.delayed(latency);
    final rnd = Random(account.platform.index * 7919 + DateTime.now().day);
    final now = DateTime.now();
    final count = min(limit, 8 + rnd.nextInt(6));

    final posts = List.generate(count, (i) {
      final (name, user) = _authors[rnd.nextInt(_authors.length)];
      final handle = account.platform == SocialPlatform.facebook ? name : '@$user';
      final hasImage = rnd.nextDouble() < 0.4;
      final seed = '${account.platform.name}-$i-${now.day}';
      return Post(
        id: 'demo-$seed',
        platform: account.platform,
        accountId: account.id,
        authorName: name,
        authorHandle: handle,
        text: _texts[rnd.nextInt(_texts.length)],
        media: [
          if (hasImage) PostMedia(url: 'https://picsum.photos/seed/$seed/800/500'),
        ],
        createdAt: now.subtract(Duration(minutes: rnd.nextInt(60 * 24 * 14))),
        likeCount: rnd.nextInt(900),
        commentCount: rnd.nextInt(120),
        shareCount: rnd.nextInt(60),
      );
    });
    return FeedResult(posts);
  }
}
