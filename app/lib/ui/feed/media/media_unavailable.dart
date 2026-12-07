import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../widgets/common.dart';

/// Shown in place of an image or video that failed to load.
class MediaUnavailable extends StatelessWidget {
  const MediaUnavailable({super.key, this.permalink});

  /// The post on its platform, opened by "Open original".
  final String? permalink;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.foam,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.broken_image_outlined, color: AppColors.shallows, size: 36),
                const SizedBox(height: 6),
                const Text('Media unavailable', style: TextStyle(color: AppColors.slate)),
                if (permalink != null)
                  TextButton(
                    onPressed: () => openUrl(context, permalink!),
                    child: const Text('Open original'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
