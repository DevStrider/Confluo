import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/crew_icon.dart';
import '../../core/widgets/waves.dart';

/// Pinned sliver app bar: an ocean gradient with rolling waves that fade
/// into the white page, collapsing to a deep-sea bar.
class SeaSliverAppBar extends StatelessWidget {
  const SeaSliverAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.actions = const [],
    this.bottom,
  });

  final String title;
  final String? subtitle;
  final CrewIcons? icon;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return SliverAppBar(
      pinned: true,
      expandedHeight: 150 + (bottom?.preferredSize.height ?? 0),
      backgroundColor: AppColors.deepSea,
      foregroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      iconTheme: const IconThemeData(color: AppColors.white),
      actionsIconTheme: const IconThemeData(color: AppColors.white),
      title: Row(
        children: [
          if (icon != null) ...[
            CrewIcon(icon!, size: 22, color: AppColors.white),
            const SizedBox(width: 8),
          ],
          Text(title, style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w800)),
        ],
      ),
      actions: [...actions, const SizedBox(width: 4)],
      bottom: bottom,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppColors.seaGradient),
          child: Stack(
            children: [
              if (subtitle != null)
                Positioned(
                  left: 20,
                  right: 20,
                  top: topPad + kToolbarHeight - 4,
                  child: Text(
                    subtitle!,
                    style: TextStyle(
                      color: AppColors.white.withValues(alpha: 0.92),
                      fontSize: 14,
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: bottom?.preferredSize.height ?? 0,
                child: const AnimatedSea(
                  height: 46,
                  colors: [Color(0x55FFFFFF), Color(0x99EAF7FD), AppColors.mist],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
