import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../models/social_platform.dart';
import '../widgets/common.dart';

Future<void> showConnectSheet(BuildContext context, SocialPlatform platform) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ConnectSheet(platform: platform),
  );
}

/// Log in with Twitch or Tumblr through the Confluo server.
class ConnectSheet extends StatelessWidget {
  const ConnectSheet({super.key, required this.platform});

  final SocialPlatform platform;

  @override
  Widget build(BuildContext context) {
    final p = platform;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PlatformBadge(p, showLabel: true),
              const SizedBox(width: 10),
              Text(
                'Connect ${p.label}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: p.brandColor, foregroundColor: AppColors.white),
            icon: const Icon(Icons.login_rounded),
            label: Text('Log in with ${p.label}'),
            onPressed: null,
          ),
        ],
      ),
    );
  }
}
