import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'crew_icon.dart';

/// Spinning shuriken used as the app's loading indicator.
class ShurikenLoader extends StatefulWidget {
  const ShurikenLoader({super.key, this.size = 36, this.color = AppColors.sea});

  final double size;
  final Color color;

  @override
  State<ShurikenLoader> createState() => _ShurikenLoaderState();
}

class _ShurikenLoaderState extends State<ShurikenLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _c,
      child: CrewIcon(CrewIcons.shuriken, size: widget.size, color: widget.color),
    );
  }
}
