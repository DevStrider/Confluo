import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoSliverRefreshControl, RefreshIndicatorMode;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/crew_icon.dart';
import '../../core/widgets/shuriken_loader.dart';

/// Pull-to-refresh sliver: a shuriken that turns as you pull, then spins
/// while the feed reloads. Put it right after the app bar in a
/// [CustomScrollView] whose physics bounce (see [shurikenScrollPhysics]).
class ShurikenRefreshControl extends StatelessWidget {
  const ShurikenRefreshControl({super.key, required this.onRefresh});

  final Future<void> Function() onRefresh;

  static const _size = 30.0;

  @override
  Widget build(BuildContext context) {
    return CupertinoSliverRefreshControl(
      onRefresh: onRefresh,
      refreshTriggerPullDistance: 90,
      refreshIndicatorExtent: 56,
      builder: (context, mode, pulled, trigger, extent) {
        if (mode == RefreshIndicatorMode.inactive) return const SizedBox.shrink();
        final progress = (pulled / trigger).clamp(0.0, 1.0);
        final spinning = mode == RefreshIndicatorMode.refresh || mode == RefreshIndicatorMode.armed;
        return Center(
          child: Opacity(
            opacity: spinning ? 1 : progress,
            child:
                spinning
                    ? const ShurikenLoader(size: _size, color: AppColors.ninjaOrange)
                    : Transform.rotate(
                      angle: progress * 2 * math.pi,
                      child: const CrewIcon(CrewIcons.shuriken, size: _size, color: AppColors.ninjaOrange),
                    ),
          ),
        );
      },
    );
  }
}

/// Bouncing physics on every platform, so the pull gesture reaches
/// [ShurikenRefreshControl] on Android too.
const shurikenScrollPhysics = BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
