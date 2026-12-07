import 'package:material_ui/material_ui.dart';

/// Every network Confluo can pull a feed from. The names match the server's
/// platform ids exactly (`twitch`, `tumblr`).
enum SocialPlatform {
  twitch('Twitch', 'TW', Color(0xFF9146FF)),
  tumblr('Tumblr', 'TB', Color(0xFF001935));

  const SocialPlatform(this.label, this.short, this.brandColor);

  final String label;
  final String short;

  /// Only used for the platform badge and stripe on each post.
  final Color brandColor;

  static SocialPlatform fromName(String name) => SocialPlatform.values.firstWhere((p) => p.name == name);
}
