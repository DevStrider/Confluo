import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Hand-drawn SVG icons inspired by One Piece and Naruto (originals made for
/// this project, see assets/icons/README.md).
enum CrewIcons {
  shipWheel('ship_wheel'),
  logPose('log_pose'),
  strawHat('straw_hat'),
  waves('waves'),
  kunai('kunai'),
  shuriken('shuriken'),
  scroll('scroll'),
  leafSwirl('leaf_swirl'),
  headband('headband'),
  ramen('ramen'),
  chakraSpiral('chakra_spiral');

  const CrewIcons(this.file);
  final String file;

  String get asset => 'assets/icons/$file.svg';
}

class CrewIcon extends StatelessWidget {
  const CrewIcon(this.icon, {super.key, this.size = 24, this.color});

  final CrewIcons icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? IconTheme.of(context).color ?? Colors.black;
    return SvgPicture.asset(
      icon.asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
    );
  }
}

class ConfluoLogo extends StatelessWidget {
  const ConfluoLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/icons/logo.svg', width: size, height: size);
}
