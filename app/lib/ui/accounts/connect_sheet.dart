import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/shuriken_loader.dart';
import '../../models/social_platform.dart';
import '../../state/accounts_controller.dart';
import '../../state/feed_controller.dart';
import '../widgets/common.dart';

Future<void> showConnectSheet(BuildContext context, SocialPlatform platform) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ConnectSheet(platform: platform),
  );
}

/// Login for one platform. The platform's own login page opens in a browser
/// sheet, so the app never sees the password.
class ConnectSheet extends StatefulWidget {
  const ConnectSheet({super.key, required this.platform});

  final SocialPlatform platform;

  @override
  State<ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends State<ConnectSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _logIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final connected = await context.read<AccountsController>().connect(widget.platform);
      if (!mounted || !connected) return;
      // Also when the same account logged in again after its login expired.
      context.read<FeedController>().refresh();
      Navigator.pop(context);
      showSnack(context, '${widget.platform.label} connected');
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.platform;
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
            icon: _busy ? const ShurikenLoader(size: 20) : const Icon(Icons.login_rounded),
            label: Text('Log in with ${p.label}'),
            onPressed: _busy ? null : _logIn,
          ),
          const SizedBox(height: 8),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: AppColors.hatBand))
          else
            Text(
              'Opens the ${p.label} login page. Confluo never sees your password.',
              style: const TextStyle(color: AppColors.slate, fontSize: 12.5),
            ),
        ],
      ),
    );
  }
}
