import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/crew_icon.dart';

class SeaNavItem {
  const SeaNavItem({required this.icon, required this.label, this.badge = 0});

  final CrewIcons icon;
  final String label;
  final int badge;
}

/// Facebook-style bottom navigation: white bar, icons with short labels and
/// an indicator for the active tab, but drawn as a small sea wave and with
/// a rolling wave line along the top edge.
class SeaNavBar extends StatelessWidget {
  const SeaNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<SeaNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      elevation: 8,
      shadowColor: AppColors.deepSea.withValues(alpha: 0.25),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              height: 6,
              width: double.infinity,
              child: CustomPaint(painter: _TopWaveLine()),
            ),
            SizedBox(
              height: 58,
              child: Row(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Expanded(
                      child: _NavButton(
                        item: items[i],
                        selected: i == currentIndex,
                        onTap: () => onTap(i),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.selected, required this.onTap});

  final SeaNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.sea : AppColors.slate;
    return Semantics(
      selected: selected,
      button: true,
      label: item.label,
      child: InkResponse(
        onTap: onTap,
        highlightShape: BoxShape.rectangle,
        containedInkWell: true,
        splashColor: AppColors.foam,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: item.badge > 0,
              label: Text('${item.badge}'),
              backgroundColor: AppColors.hatBand,
              child: AnimatedScale(
                scale: selected ? 1.12 : 1,
                duration: const Duration(milliseconds: 180),
                child: CrewIcon(item.icon, size: 24, color: color),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              item.label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedOpacity(
              opacity: selected ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: const SizedBox(
                width: 28,
                height: 5,
                child: CustomPaint(painter: _WaveIndicator()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thin wavy line in sea blue along the top of the bar.
class _TopWaveLine extends CustomPainter {
  const _TopWaveLine();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, size.height / 2);
    for (double x = 0; x <= size.width; x += 2) {
      path.lineTo(x, size.height / 2 + 2 * math.sin(2 * math.pi * x / 48));
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = const LinearGradient(
          colors: [AppColors.shallows, AppColors.sea, AppColors.shallows],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Small wave under the active tab icon.
class _WaveIndicator extends CustomPainter {
  const _WaveIndicator();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, size.height / 2);
    for (double x = 0; x <= size.width; x += 1) {
      path.lineTo(x, size.height / 2 + 1.6 * math.sin(2 * math.pi * x / (size.width / 2)));
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = AppColors.sea,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
