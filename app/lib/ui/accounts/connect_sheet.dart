import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/shuriken_loader.dart';
import '../../models/social_platform.dart';
import '../../state/accounts_controller.dart';
import '../widgets/common.dart';

Future<void> showConnectSheet(BuildContext context, SocialPlatform platform) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ConnectSheet(platform: platform),
  );
}

/// Log in with Twitch or Tumblr through the Confluo server. The login page
/// opens in a browser sheet; the server keeps the tokens.
class ConnectSheet extends StatefulWidget {
  const ConnectSheet({super.key, required this.platform});

  final SocialPlatform platform;

  @override
  State<ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends State<ConnectSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _login() async {
    final accounts = context.read<AccountsController>();
    final p = widget.platform;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await accounts.connect(p);
      if (!mounted) return;
      if (accounts.forPlatform(p).isEmpty) return; // login sheet closed by the user
      Navigator.pop(context);
      showSnack(context, '${p.label} connected');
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
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.foam, borderRadius: BorderRadius.circular(12)),
            child: Text(
              'You log in on ${p.label}\'s own page. Your login stays on the Confluo server; '
              'this phone only keeps a session key.',
              style: const TextStyle(fontSize: 13, color: AppColors.abyss),
            ),
          ),
          const SizedBox(height: 16),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!, style: const TextStyle(color: AppColors.hatBand)),
            ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: p.brandColor,
              foregroundColor: AppColors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            icon:
                _busy
                    ? const ShurikenLoader(size: 20, color: AppColors.white)
                    : const Icon(Icons.login_rounded),
            label: Text('Log in with ${p.label}'),
            onPressed: _busy ? null : _login,
          ),
        ],
      ),
    );
  }
}
