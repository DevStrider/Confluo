import 'social_platform.dart';

enum MediaType { image, video }

class PostMedia {
  const PostMedia({required this.url, this.type = MediaType.image, this.previewUrl});

  final String url;
  final MediaType type;

  /// Thumbnail for videos.
  final String? previewUrl;

  String get displayUrl => previewUrl ?? url;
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
  final String text;
  final List<PostMedia> media;
  final DateTime createdAt;
  final String? permalink;
  final int? likeCount;
  final int? commentCount;

  /// Reposts / retweets / boosts / shares.
  final int? shareCount;

  /// Unique across platforms.
  String get key => '${platform.name}:$id';

  /// Used by the author filter; handles are unique per platform.
  String get authorKey => '${platform.name}:${authorHandle.toLowerCase()}';
}
