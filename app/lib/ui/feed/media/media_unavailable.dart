import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../widgets/common.dart';

/// Shown in place of a photo or video that is gone or can't be loaded.
class MediaUnavailable extends StatelessWidget {
  const MediaUnavailable({super.key, required this.permalink});

  /// The post on its platform, where the media may still work.
  final String? permalink;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.foam,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.broken_image_outlined, color: AppColors.shallows, size: 40),
              const SizedBox(height: 6),
              const Text('Media unavailable', style: TextStyle(color: AppColors.slate)),
              if (permalink case final url?)
                TextButton(onPressed: () => openUrl(context, url), child: const Text('Open original')),
            ],
          ),
        ),
      ),
    );
  }
}
