import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_colors.dart';
import 'image_gallery.dart';
import 'media_unavailable.dart';

/// Poster until tapped, then plays inline. Tap again to pause / resume.
class VideoPlayerView extends StatefulWidget {
  const VideoPlayerView({super.key, required this.url, this.posterUrl, this.permalink, this.aspectRatio});

  final String url;
  final String? posterUrl;
  final String? permalink;
  final double? aspectRatio;

  @override
  State<VideoPlayerView> createState() => _VideoPlayerViewState();
}

class _VideoPlayerViewState extends State<VideoPlayerView> {
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _starting = false;

  Future<void> _start() async {
    setState(() => _starting = true);
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    try {
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      await c.setLooping(true);
      await c.play();
      setState(() => _controller = c);
    } catch (_) {
      await c.dispose();
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _toggle() {
    final c = _controller;
    if (c == null) {
      if (!_starting) _start();
      return;
    }
    setState(() => c.value.isPlaying ? c.pause() : c.play());
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final ratio = (c?.value.aspectRatio ?? widget.aspectRatio ?? 16 / 9).clamp(0.6, 2.4);
    if (_failed) return AspectRatio(aspectRatio: ratio, child: MediaUnavailable(permalink: widget.permalink));

    return AspectRatio(
      aspectRatio: ratio,
      child: GestureDetector(
        onTap: _toggle,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (c != null)
              ColoredBox(
                color: Colors.black,
                child: Center(child: AspectRatio(aspectRatio: c.value.aspectRatio, child: VideoPlayer(c))),
              )
            else if (widget.posterUrl != null)
              NetworkMedia(url: widget.posterUrl!, permalink: widget.permalink)
            else
              const ColoredBox(color: AppColors.abyss),
            if (c == null || !c.value.isPlaying) PlayOverlay(busy: _starting),
            if (c != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: VideoProgressIndicator(
                  c,
                  allowScrubbing: true,
                  colors: const VideoProgressColors(
                    playedColor: AppColors.ninjaOrange,
                    bufferedColor: Color(0x66FFFFFF),
                    backgroundColor: Color(0x33FFFFFF),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The round play button drawn over posters and thumbnails.
class PlayOverlay extends StatelessWidget {
  const PlayOverlay({super.key, this.busy = false});

  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: CircleAvatar(
        radius: 26,
        backgroundColor: const Color(0x99083B6B),
        child:
            busy
                ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.white),
                )
                : const Icon(Icons.play_arrow_rounded, color: AppColors.white, size: 34),
      ),
    );
  }
}
