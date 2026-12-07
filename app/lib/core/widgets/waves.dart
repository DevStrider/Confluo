import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_colors.dart';

/// How long the sea takes to roll by one full wave.
const _rollTime = Duration(seconds: 6);

/// A layer of sine waves. [phase] in 0..1 shifts the crest horizontally.
///
/// Every sea reads the same clock (the frame's timestamp) and [page] says
/// which screen-wide stretch of it to draw, so the seas of two neighbouring
/// tabs join up exactly where the tabs meet.
class WavePainter extends CustomPainter {
  WavePainter({
    required this.color,
    this.phase = 0,
    this.amplitude = 8,
    this.wavelength = 120,
    this.baseline = 0.5,
    this.direction = 1,
    this.page = 0,
    super.repaint,
  });

  final Color color;
  final double phase;
  final double amplitude;
  final double wavelength;

  /// Vertical position of the wave's midline as a fraction of the height.
  final double baseline;

  /// 1 or -1: which way the layer rolls. 0 keeps it still.
  final int direction;

  /// 0 for the first tab, 1 for the one to its right, ...
  final int page;

  /// Height of the water at [x]. [time] in 0..1 is how far the sea has rolled.
  double surfaceAt(double x, Size size, double time) {
    final worldX = page * size.width + x;
    return size.height * baseline +
        amplitude * math.sin(2 * math.pi * (worldX / wavelength + phase + direction * time));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final now = SchedulerBinding.instance.currentFrameTimeStamp.inMicroseconds;
    final time = (now % _rollTime.inMicroseconds) / _rollTime.inMicroseconds;
    final path = Path()..moveTo(0, size.height);
    for (double x = 0; x < size.width; x += 2) {
      path.lineTo(x, surfaceAt(x, size, time));
    }
    path
      ..lineTo(size.width, surfaceAt(size.width, size, time)) // right up to the edge: no gap at the seam
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(WavePainter old) =>
      old.phase != phase ||
      old.color != color ||
      old.amplitude != amplitude ||
      old.wavelength != wavelength ||
      old.baseline != baseline ||
      old.direction != direction ||
      old.page != page;
}

/// Tells the [AnimatedSea]s below it which tab they are on.
class SeaPage extends InheritedWidget {
  const SeaPage({super.key, required this.page, required super.child});

  final int page;

  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SeaPage>()?.page ?? 0;

  @override
  bool updateShouldNotify(SeaPage old) => old.page != page;
}

/// Layered waves rolling continuously (foam, shallows, sea by default).
class AnimatedSea extends StatefulWidget {
  const AnimatedSea({
    super.key,
    this.height = 80,
    this.colors = const [AppColors.foam, AppColors.shallows, AppColors.sea],
    this.animate = true,
  });

  final double height;
  final List<Color> colors;
  final bool animate;

  @override
  State<AnimatedSea> createState() => _AnimatedSeaState();
}

class _AnimatedSeaState extends State<AnimatedSea> with SingleTickerProviderStateMixin {
  /// Only asks for a repaint every frame; the painter reads the time itself.
  late final AnimationController _c = AnimationController(vsync: this, duration: _rollTime);

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = SeaPage.of(context);
    // Own layer: the waves repaint every frame, the rest of the screen doesn't have to.
    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.colors.length; i++)
              CustomPaint(
                painter: WavePainter(
                  color: widget.colors[i],
                  phase: i * 0.33,
                  amplitude: 7.0 - i,
                  wavelength: 140.0 + i * 40,
                  baseline: 0.35 + i * 0.2,
                  direction: !widget.animate ? 0 : (i.isEven ? 1 : -1),
                  page: page,
                  repaint: _c,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Clips the bottom edge of a child into a single wave (for headers).
class WaveBottomClipper extends CustomClipper<Path> {
  const WaveBottomClipper({this.amplitude = 10, this.wavelength = 160});

  final double amplitude;
  final double wavelength;

  @override
  Path getClip(Size size) {
    final path = Path()..lineTo(0, size.height - amplitude);
    for (double x = 0; x <= size.width; x += 2) {
      path.lineTo(x, size.height - amplitude + amplitude * math.sin(2 * math.pi * x / wavelength));
    }
    path
      ..lineTo(size.width, 0)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(WaveBottomClipper oldClipper) =>
      oldClipper.amplitude != amplitude || oldClipper.wavelength != wavelength;
}
