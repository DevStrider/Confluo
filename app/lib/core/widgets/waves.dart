import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// A layer of sine waves. [phase] in 0..1 shifts the crest horizontally.
class WavePainter extends CustomPainter {
  WavePainter({
    required this.color,
    this.phase = 0,
    this.amplitude = 8,
    this.wavelength = 120,
    this.baseline = 0.5,
  });

  final Color color;
  final double phase;
  final double amplitude;
  final double wavelength;

  /// Vertical position of the wave's midline as a fraction of the height.
  final double baseline;

  @override
  void paint(Canvas canvas, Size size) {
    final y0 = size.height * baseline;
    final shift = phase * 2 * math.pi;
    final path = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 2) {
      final y = y0 + amplitude * math.sin(2 * math.pi * x / wavelength + shift);
      path.lineTo(x, y);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(WavePainter old) =>
      old.phase != phase || old.color != color || old.amplitude != amplitude;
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
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6));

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
    // Own layer: the waves repaint every frame, the rest of the screen doesn't have to.
    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: _c,
          builder:
              (context, _) => Stack(
                fit: StackFit.expand,
                children: [
                  for (var i = 0; i < widget.colors.length; i++)
                    CustomPaint(
                      painter: WavePainter(
                        color: widget.colors[i],
                        phase: (i.isEven ? _c.value : -_c.value) + i * 0.33,
                        amplitude: 7.0 - i,
                        wavelength: 140.0 + i * 40,
                        baseline: 0.35 + i * 0.2,
                      ),
                    ),
                ],
              ),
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
