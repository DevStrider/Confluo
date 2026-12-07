import 'social_platform.dart';

/// `embed` is a Twitch player URL or an external video link.
enum MediaType { image, video, embed }

class PostMedia {
  const PostMedia({required this.url, this.type = MediaType.image, this.previewUrl, this.width, this.height});

  final String url;
  final MediaType type;

  /// Thumbnail for videos and embeds.
  final String? previewUrl;
  final int? width;
  final int? height;

  String get displayUrl => previewUrl ?? url;

  /// Width / height when the server knows both, else null.
  double? get aspectRatio =>
      width != null && height != null && width! > 0 && height! > 0 ? width! / height! : null;

  factory PostMedia.fromJson(Map<String, dynamic> json) => PostMedia(
    url: json['url'] as String,
    type: MediaType.values.firstWhere((t) => t.name == json['type'], orElse: () => MediaType.image),
    previewUrl: json['thumbnailUrl'] as String?,
    width: (json['width'] as num?)?.toInt(),
    height: (json['height'] as num?)?.toInt(),
  );
}

/// One post, normalised from any platform's payload.
class Post {
  const Post({
    required this.id,
    required this.platform,
    required this.accountId,
    required this.authorName,
    required this.authorHandle,
    this.authorAvatarUrl,
    this.kind = 'text',
    this.title,
    required this.text,
    this.media = const [],
    required this.createdAt,
    this.permalink,
    this.likeCount,
    this.commentCount,
    this.shareCount,
  });

  /// The platform's own post id.
  final String id;
  final SocialPlatform platform;

  /// The connected [SocialAccount] whose feed this post came from.
  final String accountId;
  final String authorName;
  final String authorHandle;
  final String? authorAvatarUrl;

  /// `vod`, `clip`, `photo`, `video` or `text`.
  final String kind;

  /// Twitch VOD / clip title.
  final String? title;
  final String text;
  final List<PostMedia> media;
  final DateTime createdAt;
  final String? permalink;

  /// Only demo posts have counts; the server does not send them.
  final int? likeCount;
  final int? commentCount;

  /// Reblogs / shares.
  final int? shareCount;

  /// Unique across platforms.
  String get key => '${platform.name}:$id';

  /// Used by the author filter; handles are unique per platform.
  String get authorKey => '${platform.name}:${authorHandle.toLowerCase()}';

  /// The same post, credited to another linked account.
  Post withAccountId(String accountId) => Post(
    id: id,
    platform: platform,
    accountId: accountId,
    authorName: authorName,
    authorHandle: authorHandle,
    authorAvatarUrl: authorAvatarUrl,
    kind: kind,
    title: title,
    text: text,
    media: media,
    createdAt: createdAt,
    permalink: permalink,
    likeCount: likeCount,
    commentCount: commentCount,
    shareCount: shareCount,
  );

  /// Nothing the app can show (e.g. a Tumblr post type it doesn't render).
  bool get isBlank => text.trim().isEmpty && (title ?? '').trim().isEmpty && media.isEmpty;

  bool get hasMetrics => likeCount != null || commentCount != null || shareCount != null;

  /// Parses one `FeedPost` from the Confluo server (`GET /api/feed`).
  factory Post.fromJson(Map<String, dynamic> json) {
    final platform = SocialPlatform.fromName(json['platform'] as String);
    final author = json['author'] as Map<String, dynamic>;
    final name = author['name'] as String;
    return Post(
      id: json['platformPostId'] as String,
      platform: platform,
      accountId: '${platform.name}:server',
      authorName: name,
      authorHandle: name,
      authorAvatarUrl: author['avatarUrl'] as String?,
      kind: json['kind'] as String? ?? 'text',
      title: json['title'] as String?,
      text: json['text'] as String? ?? '',
      media: [
        for (final m in (json['media'] as List? ?? const [])) PostMedia.fromJson(m as Map<String, dynamic>),
      ],
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      permalink: json['postUrl'] as String?,
    );
  }
}
