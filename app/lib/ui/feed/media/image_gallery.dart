import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/post.dart';
import 'media_unavailable.dart';

/// One image, or a swipeable photo set with dots and a "1/4" counter.
class ImageGallery extends StatefulWidget {
  const ImageGallery({super.key, required this.images, this.permalink});

  final List<PostMedia> images;
  final String? permalink;

  @override
  State<ImageGallery> createState() => _ImageGalleryState();
}

class _ImageGalleryState extends State<ImageGallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    final ratio = (images.first.aspectRatio ?? 16 / 10).clamp(0.6, 2.4);
    if (images.length == 1) {
      return AspectRatio(
        aspectRatio: ratio,
        child: NetworkMedia(url: images.first.displayUrl, permalink: widget.permalink),
      );
    }
    return AspectRatio(
      aspectRatio: ratio,
      child: Stack(
        children: [
          PageView.builder(
            itemCount: images.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => NetworkMedia(url: images[i].displayUrl, permalink: widget.permalink),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0x99083B6B),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_page + 1}/${images.length}',
                style: const TextStyle(color: AppColors.white, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Positioned(
            bottom: 8,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < images.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _page ? AppColors.ninjaOrange : AppColors.white.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `Image.network` that shows [MediaUnavailable] when the URL is dead.
class NetworkMedia extends StatelessWidget {
  const NetworkMedia({super.key, required this.url, this.permalink});

  final String url;
  final String? permalink;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      loadingBuilder:
          (_, child, progress) => progress == null ? child : const ColoredBox(color: AppColors.foam),
      errorBuilder: (_, _, _) => MediaUnavailable(permalink: permalink),
    );
  }
}
