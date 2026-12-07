import '../../models/post.dart';
import '../../models/social_account.dart';

class FeedResult {
  const FeedResult(this.posts, {this.updatedAccount});

  final List<Post> posts;

  /// Set when the source refreshed the account's tokens, so the caller can
  /// persist them.
  final SocialAccount? updatedAccount;
}

/// Somewhere an account's posts can be loaded from.
abstract class SocialSource {
  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30});
}
