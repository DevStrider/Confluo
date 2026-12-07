import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// An image that fills its box, decoded no larger than it is shown: Tumblr
/// sends originals of several thousand pixels.
class NetworkPhoto extends StatelessWidget {
  const NetworkPhoto(this.url, {super.key, this.fit = BoxFit.cover, required this.onError});

  final String url;
  final BoxFit fit;

  /// Shown when the image can't be loaded.
  final Widget onError;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder:
          (context, box) => Image.network(
            url,
            fit: fit,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: (box.maxWidth * MediaQuery.devicePixelRatioOf(context)).round(),
            loadingBuilder:
                (_, child, progress) => progress == null ? child : const ColoredBox(color: AppColors.foam),
            errorBuilder: (_, _, _) => onError,
          ),
    );
  }
}

/// A video's thumbnail with a play button on it.
class PlayableThumbnail extends StatelessWidget {
  const PlayableThumbnail({super.key, required this.url, required this.onPlay, this.child});

  final String? url;
  final VoidCallback onPlay;

  /// Replaces the play button, e.g. while the video loads.
  final Widget? child;

  static const _blank = ColoredBox(color: AppColors.abyss);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPlay,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // The video may still play when only its thumbnail is missing.
          if (url case final url?) NetworkPhoto(url, onError: _blank) else _blank,
          Center(
            child:
                child ??
                const CircleAvatar(
                  radius: 26,
                  backgroundColor: Color(0x99083B6B),
                  child: Icon(Icons.play_arrow_rounded, color: AppColors.white, size: 34),
                ),
          ),
        ],
      ),
    );
  }
}
