import 'social_platform.dart';

/// [embed] is a page to open or embed rather than a file to play: the
/// Twitch player, or an external video link in a Tumblr post.
enum MediaType { image, video, embed }

class PostMedia {
  const PostMedia({required this.url, this.type = MediaType.image, this.previewUrl, this.width, this.height});

  factory PostMedia.fromJson(Map<String, dynamic> json) => PostMedia(
    url: json['url'] as String,
    type: MediaType.values.byName(json['type'] as String),
    previewUrl: json['thumbnailUrl'] as String?,
    width: (json['width'] as num?)?.toInt(),
    height: (json['height'] as num?)?.toInt(),
  );

  final String url;
  final MediaType type;

  /// Thumbnail for videos and embeds.
  final String? previewUrl;
  final int? width;
  final int? height;

  String get displayUrl => previewUrl ?? url;
}

/// One post, in the same shape for every platform.
class Post {
  const Post({
    required this.id,
    required this.platform,
    required this.accountId,
    this.kind = 'text',
    required this.authorName,
    required this.authorHandle,
    this.authorAvatarUrl,
    this.title,
    required this.text,
    this.media = const [],
    required this.createdAt,
    this.permalink,
    this.likeCount,
    this.commentCount,
    this.shareCount,
  });

  /// Reads a post as the server's `GET /api/feed` sends it.
  factory Post.fromJson(Map<String, dynamic> json) {
    final author = json['author'] as Map<String, dynamic>;
    final name = author['name'] as String;
    return Post(
      id: json['platformPostId'] as String,
      platform: SocialPlatform.fromName(json['platform'] as String),
      accountId: '${json['platform']}:server',
      kind: json['kind'] as String,
      authorName: name,
      authorHandle: name,
      authorAvatarUrl: author['avatarUrl'] as String?,
      title: json['title'] as String?,
      text: json['text'] as String? ?? '',
      media: [for (final m in json['media'] as List) PostMedia.fromJson(m as Map<String, dynamic>)],
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
      permalink: json['postUrl'] as String?,
    );
  }

  /// The same post, as part of [accountId]'s feed.
  Post withAccount(String accountId) => Post(
    id: id,
    platform: platform,
    accountId: accountId,
    kind: kind,
    authorName: authorName,
    authorHandle: authorHandle,
    authorAvatarUrl: authorAvatarUrl,
    title: title,
    text: text,
    media: media,
    createdAt: createdAt,
    permalink: permalink,
    likeCount: likeCount,
    commentCount: commentCount,
    shareCount: shareCount,
  );

  /// The platform's own post id.
  final String id;
  final SocialPlatform platform;

  /// The connected [SocialAccount] whose feed this post came from.
  final String accountId;

  /// `vod`, `clip`, `photo`, `video` or `text`.
  final String kind;
  final String authorName;
  final String authorHandle;
  final String? authorAvatarUrl;

  /// Twitch stream or clip title; Tumblr posts have none.
  final String? title;
  final String text;
  final List<PostMedia> media;
  final DateTime createdAt;
  final String? permalink;

  /// The counts are only known for demo posts; the server does not send them.
  final int? likeCount;
  final int? commentCount;

  /// Reblogs / shares.
  final int? shareCount;

  /// Nothing the app can show, e.g. a Tumblr post type it doesn't render.
  bool get isBlank => text.trim().isEmpty && (title ?? '').trim().isEmpty && media.isEmpty;

  /// Unique across platforms.
  String get key => '${platform.name}:$id';

  /// Used by the author filter; handles are unique per platform.
  String get authorKey => '${platform.name}:${authorHandle.toLowerCase()}';
}
