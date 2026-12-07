import 'package:material_ui/material_ui.dart';

/// Every network Confluo can pull a feed from. The enum names match the
/// `platform` values in the server's database and JSON.
enum SocialPlatform {
  twitch('Twitch', 'TW', Color(0xFF9146FF)),
  tumblr('Tumblr', 'TB', Color(0xFF001935));

  const SocialPlatform(this.label, this.short, this.brandColor);

  final String label;
  final String short;

  /// Only used to mark which platform a post or account belongs to.
  final Color brandColor;

  static SocialPlatform fromName(String name) => SocialPlatform.values.firstWhere((p) => p.name == name);
}
