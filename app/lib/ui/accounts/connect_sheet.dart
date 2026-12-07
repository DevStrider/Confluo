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

/// Login for one platform. The button stays disabled until the app talks to
/// the Confluo server, which runs the login (plan Task 11).
class ConnectSheet extends StatelessWidget {
  const ConnectSheet({super.key, required this.platform});

  final SocialPlatform platform;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PlatformBadge(platform, showLabel: true),
              const SizedBox(width: 10),
              Text(
                'Connect ${platform.label}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.login_rounded),
            label: Text('Log in with ${platform.label}'),
            onPressed: null,
          ),
          const SizedBox(height: 6),
          const Text(
            'Login is coming soon. Turn on the demo crew to look around.',
            style: TextStyle(color: AppColors.slate, fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}
