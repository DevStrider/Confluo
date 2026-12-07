import 'package:material_ui/material_ui.dart';

import '../../../models/post.dart';
import '../../widgets/common.dart';
import 'image_gallery.dart';
import 'twitch_embed_screen.dart';
import 'video_player_view.dart';

/// Picks the right widget for a post's media: a photo (set), an inline
/// video, or a Twitch / external player behind a thumbnail.
class MediaView extends StatelessWidget {
  const MediaView({super.key, required this.media, required this.permalink, this.title});

  final List<PostMedia> media;
  final String? permalink;

  /// Shown in the Twitch player's app bar.
  final String? title;

  @override
  Widget build(BuildContext context) {
    if (media.isEmpty) return const SizedBox.shrink();
    final first = media.first;
    return switch (first.type) {
      MediaType.video => VideoPlayerView(
        url: first.url,
        posterUrl: first.previewUrl,
        permalink: permalink,
        aspectRatio: first.aspectRatio,
      ),
      MediaType.embed => _EmbedThumbnail(media: first, permalink: permalink, title: title),
      MediaType.image => ImageGallery(
        images: media.where((m) => m.type == MediaType.image).toList(),
        permalink: permalink,
      ),
    };
  }
}

class _EmbedThumbnail extends StatelessWidget {
  const _EmbedThumbnail({required this.media, required this.permalink, this.title});

  final PostMedia media;
  final String? permalink;
  final String? title;

  void _open(BuildContext context) {
    if (TwitchEmbedScreen.canPlay(media.url)) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TwitchEmbedScreen(embedUrl: media.url, fallbackUrl: permalink, title: title),
        ),
      );
    } else {
      openUrl(context, media.url);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: (media.aspectRatio ?? 16 / 9).clamp(0.6, 2.4),
      child: GestureDetector(
        onTap: () => _open(context),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (media.previewUrl != null)
              NetworkMedia(url: media.previewUrl!, permalink: permalink)
            else
              const ColoredBox(color: Color(0xFF18181B)),
            const PlayOverlay(),
          ],
        ),
      ),
    );
  }
}
