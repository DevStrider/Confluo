import 'dart:math';

import '../../models/post.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';

class FeedResult {
  const FeedResult(this.posts);

  final List<Post> posts;
}

/// Offline sample data so the whole app (merge, sort, filters, media) can be
/// shown without the server. One demo account per platform.
class DemoSource {
  DemoSource({this.latency = const Duration(milliseconds: 600)});

  final Duration latency;

  static List<SocialAccount> demoAccounts() => [
    for (final p in SocialPlatform.values)
      SocialAccount(
        id: SocialAccount.makeId(p, 'demo'),
        platform: p,
        handle: switch (p) {
          SocialPlatform.twitch => '@confluo_crew',
          SocialPlatform.tumblr => 'confluo',
        },
        displayName: 'Confluo Crew',
        isDemo: true,
        connectedAt: DateTime.now(),
      ),
  ];

  static const _channels = [
    'GrandLineGazette',
    'SeaChefDaily',
    'KunaiCodingClub',
    'StormWatchLive',
    'TreasureHuntersGuild',
  ];

  static const _streamTitles = [
    'Charting the eastern currents, live from the crow\'s nest',
    'Cooking sea king skewers for the whole crew',
    'Coding a tide tracker in Flutter (part 3)',
    'Storm chasing: the eastern sea lanes tonight',
    'Treasure map speedrun, any% no log pose',
  ];

  static const _clipTitles = [
    'He actually caught the kunai',
    'Ramen broth reveal',
    'Wave hits the camera',
    'Shadow clone jutsu fail',
  ];

  static const _blogs = [
    'leaf-village-ramen',
    'thousand-waves-travel',
    'compass-and-map-co',
    'shinobi-study-group',
    'harbor-town-news',
  ];

  static const _texts = [
    'Calm seas this morning. Perfect day to set sail for the next island.',
    'Our navigator mapped three new currents this week. Charts are up on the site.',
    'Reminder: networks lab report is due Tuesday. Bring your packet captures!',
    'Ramen tasting night was a success. The miso broth won by a landslide.',
    'Found an old log pose at the market. It still points somewhere...',
    'Group study session tonight: OAuth 2.0 and why tokens never leave the server.',
    'Sunset from the crow\'s nest. No filter needed.',
    'Throwback to the festival fireworks over the harbor.',
    'Hot take: the best feed is the one that merges all your feeds.',
    'Scroll of the day: rules matter, but never leave a crewmate behind.',
  ];

  /// A short public sample clip, so the demo can show inline playback.
  static const _sampleVideo = 'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4';

  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30}) async {
    await Future<void>.delayed(latency);
    final rnd = Random(account.platform.index * 7919 + DateTime.now().day);
    final now = DateTime.now();
    final count = min(limit, 10 + rnd.nextInt(5));
    DateTime when() => now.subtract(Duration(minutes: rnd.nextInt(60 * 24 * 14)));

    final posts = List.generate(count, (i) {
      final seed = '${account.platform.name}-$i-${now.day}';
      return switch (account.platform) {
        SocialPlatform.twitch => _twitch(account, i, seed, rnd, when()),
        SocialPlatform.tumblr => _tumblr(account, i, seed, rnd, when()),
      };
    });
    return FeedResult(posts);
  }

  Post _twitch(SocialAccount account, int i, String seed, Random rnd, DateTime at) {
    final channel = _channels[rnd.nextInt(_channels.length)];
    final isClip = i.isOdd;
    final thumb = PostMedia(
      url: isClip ? 'https://clips.twitch.tv/embed?clip=demo-$seed' : 'https://player.twitch.tv/?video=v$i',
      type: MediaType.embed,
      previewUrl: 'https://picsum.photos/seed/$seed/640/360',
      width: 640,
      height: 360,
    );
    return Post(
      id: '${isClip ? 'clip' : 'vod'}:demo-$seed',
      platform: SocialPlatform.twitch,
      accountId: account.id,
      authorName: channel,
      authorHandle: channel,
      kind: isClip ? 'clip' : 'vod',
      title:
          isClip
              ? _clipTitles[rnd.nextInt(_clipTitles.length)]
              : _streamTitles[rnd.nextInt(_streamTitles.length)],
      text: isClip ? 'Clipped by confluo_crew' : '',
      media: [thumb],
      createdAt: at,
      permalink: 'https://www.twitch.tv/${channel.toLowerCase()}',
      likeCount: rnd.nextInt(900),
      commentCount: rnd.nextInt(120),
      shareCount: rnd.nextInt(60),
    );
  }

  Post _tumblr(SocialAccount account, int i, String seed, Random rnd, DateTime at) {
    final blog = _blogs[rnd.nextInt(_blogs.length)];
    PostMedia photo(int n) =>
        PostMedia(url: 'https://picsum.photos/seed/$seed-$n/800/600', width: 800, height: 600);
    final (kind, media) = switch (i % 4) {
      0 => ('photo', [photo(0)]),
      1 => ('photo', [photo(0), photo(1), photo(2)]),
      2 => (
        'video',
        [
          PostMedia(
            url: _sampleVideo,
            type: MediaType.video,
            previewUrl: 'https://picsum.photos/seed/$seed-poster/640/360',
            width: 640,
            height: 360,
          ),
        ],
      ),
      _ => ('text', const <PostMedia>[]),
    };
    return Post(
      id: 'demo-$seed',
      platform: SocialPlatform.tumblr,
      accountId: account.id,
      authorName: blog,
      authorHandle: blog,
      kind: kind,
      text: _texts[rnd.nextInt(_texts.length)],
      media: media,
      createdAt: at,
      permalink: 'https://www.tumblr.com/$blog',
      likeCount: rnd.nextInt(900),
      commentCount: rnd.nextInt(120),
      shareCount: rnd.nextInt(60),
    );
  }
}
