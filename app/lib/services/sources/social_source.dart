import '../../models/post.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';

/// What the user typed in the manual "connect with token" form.
class ManualCredentials {
  const ManualCredentials({
    this.accessToken,
    this.identifier,
    this.password,
    this.instanceUrl,
  });

  final String? accessToken;

  /// Bluesky handle or email.
  final String? identifier;

  /// Bluesky app password.
  final String? password;

  /// Mastodon instance URL.
  final String? instanceUrl;
}

/// The fields a platform's manual-connect form needs.
enum CredentialField { accessToken, instanceUrl, identifier, appPassword }

class FeedResult {
  const FeedResult(this.posts, {this.updatedAccount});

  final List<Post> posts;

  /// Set when the source refreshed the account's tokens, so the caller can
  /// persist them.
  final SocialAccount? updatedAccount;
}

/// One adapter per network. Each one knows how to log in and how to turn
/// that network's JSON into [Post]s.
abstract class SocialSource {
  SocialPlatform get platform;

  /// Whether the in-app OAuth login can run with the current config.
  bool get oauthAvailable;

  /// Why OAuth is unavailable, shown under the disabled button.
  String get oauthHint;

  /// Fields for the manual form (token paste / app password).
  List<CredentialField> get manualFields;

  /// Where the user gets a token or app password for the manual form.
  String get manualHelp;

  Future<SocialAccount> connectWithOAuth({String? instanceUrl});

  Future<SocialAccount> connectManually(ManualCredentials credentials);

  Future<FeedResult> fetchFeed(SocialAccount account, {int limit = 30});
}
