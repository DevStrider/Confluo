import 'social_platform.dart';

/// A linked account on one platform. Its Twitch / Tumblr tokens live on the
/// Confluo server only; the app never sees them.
class SocialAccount {
  const SocialAccount({
    required this.id,
    required this.platform,
    required this.handle,
    required this.displayName,
    this.avatarUrl,
    this.isDemo = false,
    required this.connectedAt,
  });

  /// `<platform>:<username>` (`<platform>:demo` for the demo crew).
  final String id;
  final SocialPlatform platform;
  final String handle;
  final String displayName;
  final String? avatarUrl;
  final bool isDemo;
  final DateTime connectedAt;

  static String makeId(SocialPlatform platform, String key) => '${platform.name}:$key';
}
