import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/motion.dart';
import '../../core/widgets/crew_icon.dart';

const _indicatorWidth = 28.0;

/// Gap between the orange wave and the bottom of the bar.
const _indicatorBottom = 4.0;

class SeaNavItem {
  const SeaNavItem({required this.icon, required this.label, this.badge = 0});

  final CrewIcons icon;
  final String label;
  final int badge;
}

/// Social-app-style bottom navigation: white bar, icons with short labels and
/// an indicator for the active tab, but drawn as a small sea wave and with
/// a rolling wave line along the top edge.
class SeaNavBar extends StatelessWidget {
  const SeaNavBar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.position,
  });

  final List<SeaNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Live page position (e.g. 1.5 = between tab 1 and 2). The orange wave
  /// follows it, so it glides along with a swipe or a tap. Without it the
  /// wave sits under [currentIndex].
  final ValueListenable<double>? position;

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
            const SizedBox(height: 6, width: double.infinity, child: CustomPaint(painter: _TopWaveLine())),
            SizedBox(
              height: 58,
              child: LayoutBuilder(
                builder: (context, box) {
                  final itemWidth = box.maxWidth / items.length;
                  return Stack(
                    children: [
                      Row(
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
                      ValueListenableBuilder<double>(
                        valueListenable: position ?? ValueNotifier(currentIndex.toDouble()),
                        builder: (context, page, _) {
                          // Stretches a little mid-way between two tabs, like a wave in motion.
                          final between = page - page.floorToDouble();
                          final width = _indicatorWidth * (1 + 0.6 * math.sin(math.pi * between));
                          return Positioned(
                            left: (page + 0.5) * itemWidth - width / 2,
                            bottom: _indicatorBottom,
                            child: IgnorePointer(
                              child: SizedBox(
                                key: const ValueKey('tab-indicator'),
                                width: width,
                                height: 5,
                                child: CustomPaint(painter: TabWavePainter(page)),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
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
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Badge(
              isLabelVisible: item.badge > 0,
              label: Text('${item.badge}'),
              backgroundColor: AppColors.hatBand,
              child: AnimatedScale(
                scale: selected ? 1.12 : 1,
                duration: Motion.quick,
                curve: Motion.enter,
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
            // Room for the shared orange wave, drawn by SeaNavBar on top.
            const SizedBox(height: 5),
            const SizedBox(height: _indicatorBottom),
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

/// The orange wave under the active tab. It ripples as it travels: the
/// crests run along with [page] (the live tab position) and swell mid-way,
/// then settle back into the same calm shape on every tab.
class TabWavePainter extends CustomPainter {
  const TabWavePainter(this.page);

  final double page;

  /// How many crests roll through on the way from one tab to the next.
  static const _ripplesPerTab = 2;

  /// Height of the wave at [x], relative to its middle line.
  double offsetAt(double x, double width) {
    final swell = 1 + 0.9 * math.sin(math.pi * (page - page.floorToDouble()));
    return 1.6 * swell * math.sin(2 * math.pi * (2 * x / width - _ripplesPerTab * page));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final path = Path()..moveTo(0, middle + offsetAt(0, size.width));
    for (double x = 1; x <= size.width; x += 1) {
      path.lineTo(x, middle + offsetAt(x, size.width));
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = AppColors.ninjaOrange,
    );
  }

  @override
  bool shouldRepaint(TabWavePainter old) => old.page != page;
}
