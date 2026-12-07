import 'package:material_ui/material_ui.dart';

import '../../../models/post.dart';
import '../../widgets/common.dart';
import 'image_gallery.dart';
import 'media_unavailable.dart';
import 'network_photo.dart';
import 'twitch_embed_screen.dart';
import 'video_player_view.dart';

/// A post's photos and videos: one fills the width, several can be swiped.
class MediaView extends StatelessWidget {
  const MediaView({super.key, required this.media, required this.permalink, this.expanded = false});

  final List<PostMedia> media;

  /// The post on its platform, for media that doesn't load here.
  final String? permalink;

  /// On the post's own screen: show everything whole. In the feed, very tall
  /// or wide media is cut so one post doesn't fill the screen.
  final bool expanded;

  double get _aspectRatio {
    final PostMedia(:width, :height) = media.first;
    if (width == null || height == null || width <= 0 || height <= 0) return 16 / 10;
    final ratio = width / height;
    return expanded ? ratio : ratio.clamp(4 / 5, 2.0);
  }

  @override
  Widget build(BuildContext context) {
    if (media.isEmpty) return const SizedBox.shrink();
    final items = [for (final m in media) _item(context, m)];
    return AspectRatio(
      aspectRatio: _aspectRatio,
      child: items.length == 1 ? items.single : ImageGallery(children: items),
    );
  }

  Widget _item(BuildContext context, PostMedia m) => switch (m.type) {
    MediaType.image => NetworkPhoto(
      m.url,
      fit: expanded ? BoxFit.contain : BoxFit.cover,
      onError: MediaUnavailable(permalink: permalink),
    ),
    MediaType.video => VideoPlayerView(url: m.url, posterUrl: m.previewUrl, permalink: permalink),
    MediaType.embed => PlayableThumbnail(
      url: m.previewUrl,
      onPlay: () {
        if (!isTwitchPlayer(m.url)) {
          openUrl(context, m.url);
          return;
        }
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => TwitchEmbedScreen(embedUrl: m.url, fallbackUrl: permalink)),
        );
      },
    ),
  };
}
