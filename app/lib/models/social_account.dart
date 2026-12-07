import 'social_platform.dart';

/// An account whose posts are in the feed. Its login lives on the server.
class SocialAccount {
  const SocialAccount({
    required this.id,
    required this.platform,
    required this.handle,
    required this.displayName,
    this.isDemo = false,
    required this.connectedAt,
  });

  /// `<platform>:<username>`.
  final String id;
  final SocialPlatform platform;
  final String handle;
  final String displayName;
  final bool isDemo;
  final DateTime connectedAt;

  static String makeId(SocialPlatform platform, String key) => '${platform.name}:$key';
}
