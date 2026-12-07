import '../../models/post.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';
import 'social_source.dart';

/// Offline sample data so the whole app (merge, sort, filters) can be shown
/// without the server or a login. One demo account per platform.
class DemoSource implements SocialSource {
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

  @override
  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30}) async {
    await Future<void>.delayed(latency);
    final now = DateTime.now();
    final samples = switch (account.platform) {
      SocialPlatform.twitch => _twitch,
      SocialPlatform.tumblr => _tumblr,
    };
    return FeedResult([for (final s in samples.take(limit)) s.toPost(account, now)]);
  }

  static const _twitch = [
    _Sample.vod(
      1,
      'Grand Line Gazette',
      age: Duration(minutes: 25),
      title: 'Morning news from every island',
      text: 'Calm seas this morning. Perfect day to set sail for the next island.',
      likes: 412,
    ),
    _Sample.clip(
      2,
      'Kunai Coding Club',
      age: Duration(hours: 3),
      title: 'The bug was a missing semicolon',
      text: 'Clipped by shadow_clone_7',
      likes: 873,
    ),
    _Sample.vod(
      3,
      'Sea Chef Daily',
      age: Duration(hours: 9),
      title: 'Cooking sea king skewers live',
      text: 'New recipe: grilled sea king skewers with citrus glaze. Crew approved!',
      likes: 298,
    ),
    _Sample.clip(
      4,
      'Storm Watch',
      age: Duration(days: 1, hours: 4),
      title: 'That wave came out of nowhere',
      text: 'Clipped by crowsnest_kid',
      likes: 655,
    ),
    _Sample.vod(
      5,
      'Shinobi Study Group',
      age: Duration(days: 2, hours: 2),
      title: 'OAuth 2.0 study night',
      text: 'Group study session: OAuth 2.0 and why tokens never go in URLs.',
      likes: 187,
    ),
    _Sample.vod(
      6,
      'Kunai Coding Club',
      age: Duration(days: 4, hours: 6),
      title: 'Building a feed that merges all your feeds',
      text: 'Training arc update: 1,000 kunai throws done, 9,000 to go.',
      likes: 340,
    ),
    _Sample.clip(
      7,
      'Treasure Hunters Guild',
      age: Duration(days: 7, hours: 5),
      title: 'We actually found the chest',
      text: 'Clipped by map_reader',
      likes: 521,
    ),
    _Sample.vod(
      8,
      'Grand Line Gazette',
      age: Duration(days: 11),
      title: 'Harbor festival, full broadcast',
      text: 'Throwback to the festival fireworks over the harbor.',
      likes: 264,
    ),
  ];

  static const _tumblr = [
    _Sample.photos(
      1,
      'thousandwaves',
      age: Duration(minutes: 50),
      text: 'Sunset from the crow\'s nest. No filter needed.',
      likes: 734,
    ),
    _Sample.video(
      2,
      'leaf-village-garden',
      age: Duration(hours: 5),
      text: 'A butterfly stopped by the training grounds.',
      url: 'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
      likes: 458,
    ),
    _Sample.photos(
      3,
      'leaframen',
      age: Duration(hours: 14),
      count: 3,
      text: 'Ramen tasting night was a success. The miso broth won by a landslide.',
      likes: 611,
    ),
    _Sample.text(
      4,
      'shinobi-scrolls',
      age: Duration(days: 1, hours: 9),
      text: 'Scroll of the day: rules matter, but never leave a crewmate behind.',
      likes: 892,
    ),
    _Sample.photos(
      5,
      'compassmap',
      age: Duration(days: 3),
      count: 4,
      text: 'Our navigator mapped three new currents this week. Here are the charts.',
      likes: 203,
    ),
    _Sample.text(
      6,
      'harbortown',
      age: Duration(days: 5, hours: 3),
      text: 'Found an old log pose at the market. It still points somewhere...',
      likes: 377,
    ),
    _Sample.photos(
      7,
      'thousandwaves',
      age: Duration(days: 8, hours: 7),
      text: 'Wave height 2.3 m, wind NE 14 kn. Surf\'s up, sailors.',
      likes: 149,
    ),
    _Sample.text(
      8,
      'leaframen',
      age: Duration(days: 12, hours: 4),
      text: 'Hot take: the best feed is the one that merges all your feeds.',
      likes: 566,
    ),
  ];
}

/// One hand-written sample post. Ids are fixed, so refreshing the demo feed
/// finds the same posts again instead of adding new ones.
class _Sample {
  const _Sample.vod(
    this.id,
    this.author, {
    required this.age,
    required String this.title,
    required this.text,
    required this.likes,
  }) : kind = 'vod',
       imageCount = 1,
       url = 'https://player.twitch.tv/?video=v0';

  const _Sample.clip(
    this.id,
    this.author, {
    required this.age,
    required String this.title,
    required this.text,
    required this.likes,
  }) : kind = 'clip',
       imageCount = 1,
       url = 'https://clips.twitch.tv/embed?clip=ConfluoDemo';

  const _Sample.photos(
    this.id,
    this.author, {
    required this.age,
    required this.text,
    required this.likes,
    int count = 1,
  }) : kind = 'photo',
       title = null,
       imageCount = count,
       url = null;

  const _Sample.video(
    this.id,
    this.author, {
    required this.age,
    required this.text,
    required this.likes,
    required String this.url,
  }) : kind = 'video',
       title = null,
       imageCount = 1;

  const _Sample.text(this.id, this.author, {required this.age, required this.text, required this.likes})
    : kind = 'text',
      title = null,
      imageCount = 0,
      url = null;

  final int id;
  final String author;
  final Duration age;
  final String kind;
  final String? title;
  final String text;
  final int likes;

  /// Photos, or 1 for the thumbnail of a video.
  final int imageCount;

  /// The player page or video file; null for photo and text posts.
  final String? url;

  Post toPost(SocialAccount account, DateTime now) {
    final platform = account.platform;
    final images = [
      for (var i = 0; i < imageCount; i++)
        'https://picsum.photos/seed/confluo-${platform.name}-$id-$i/800/500',
    ];
    final isTwitch = platform == SocialPlatform.twitch;
    return Post(
      id: 'demo-$id',
      platform: platform,
      accountId: account.id,
      kind: kind,
      authorName: author,
      // Twitch channels have a login name; a Tumblr blog's name is its handle.
      authorHandle: isTwitch ? '@${author.toLowerCase().replaceAll(' ', '_')}' : author,
      title: title,
      text: text,
      media: switch (url) {
        final url? => [
          PostMedia(
            url: url,
            type: isTwitch ? MediaType.embed : MediaType.video,
            previewUrl: images.first,
            width: 800,
            height: 500,
          ),
        ],
        null => [for (final image in images) PostMedia(url: image, width: 800, height: 500)],
      },
      createdAt: now.subtract(age),
      likeCount: likes,
      commentCount: likes ~/ 9,
      shareCount: likes ~/ 14,
    );
  }
}
