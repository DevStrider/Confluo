import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/shuriken_loader.dart';
import 'media_unavailable.dart';
import 'network_photo.dart';

/// A video file that plays in place. Nothing is downloaded until the user
/// taps play; after that, a tap pauses and resumes.
class VideoPlayerView extends StatefulWidget {
  const VideoPlayerView({super.key, required this.url, this.posterUrl, required this.permalink});

  final String url;
  final String? posterUrl;
  final String? permalink;

  @override
  State<VideoPlayerView> createState() => _VideoPlayerViewState();
}

class _VideoPlayerViewState extends State<VideoPlayerView> {
  /// The video playing right now; starting another one pauses it.
  static VideoPlayerController? _playing;

  VideoPlayerController? _controller;
  bool _failed = false;

  /// False while another tab or screen covers this video.
  bool _visible = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.valuesOf(context).enabled;
    if (!_visible) _controller?.pause();
  }

  @override
  void dispose() {
    if (_playing == _controller) _playing = null;
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_controller != null) return;
    try {
      final controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      setState(() => _controller = controller);
      await controller.initialize();
      if (!mounted) return;
      setState(() {});
      if (_visible) _play(controller);
    } catch (e) {
      debugPrint('Video failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _play(VideoPlayerController controller) {
    if (_playing != controller) _playing?.pause();
    _playing = controller;
    controller.play();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_failed) return MediaUnavailable(permalink: widget.permalink);
    if (controller == null || !controller.value.isInitialized) {
      return PlayableThumbnail(
        url: widget.posterUrl,
        onPlay: _start,
        child: controller == null ? null : const ShurikenLoader(size: 44, color: AppColors.white),
      );
    }
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, player) {
        // The connection broke while playing.
        if (value.hasError) return MediaUnavailable(permalink: widget.permalink);
        return GestureDetector(
          onTap: () => value.isPlaying ? controller.pause() : _play(controller),
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              alignment: Alignment.center,
              children: [
                player!,
                if (value.isBuffering && value.isPlaying)
                  const ShurikenLoader(size: 44, color: AppColors.white)
                else if (!value.isPlaying)
                  const CircleAvatar(
                    radius: 26,
                    backgroundColor: Color(0x99083B6B),
                    child: Icon(Icons.play_arrow_rounded, color: AppColors.white, size: 34),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: VideoProgressIndicator(
                    controller,
                    allowScrubbing: true,
                    colors: const VideoProgressColors(playedColor: AppColors.ninjaOrange),
                  ),
                ),
              ],
            ),
          ),
        );
      },
      child: AspectRatio(aspectRatio: controller.value.aspectRatio, child: VideoPlayer(controller)),
    );
  }
}
