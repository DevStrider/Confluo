import 'package:flutter/material.dart';

/// Every network Confluo can pull a feed from.
///
/// The course asks for Meta (Facebook or Instagram) and X. Mastodon and
/// Bluesky are included because their APIs are free (see docs/API_PRICING.md).
enum SocialPlatform {
  facebook('Facebook', 'FB', Color(0xFF1877F2)),
  instagram('Instagram', 'IG', Color(0xFFE1306C)),
  x('X', 'X', Color(0xFF14171A)),
  mastodon('Mastodon', 'M', Color(0xFF6364FF)),
  bluesky('Bluesky', 'BS', Color(0xFF0085FF));

  const SocialPlatform(this.label, this.short, this.brandColor);

  final String label;
  final String short;

  /// Only used for the small platform badge on each post.
  final Color brandColor;

  static SocialPlatform fromName(String name) =>
      SocialPlatform.values.firstWhere((p) => p.name == name);
}
