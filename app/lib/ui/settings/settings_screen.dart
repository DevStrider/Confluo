import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/crew_icon.dart';
import '../../state/accounts_controller.dart';
import '../../state/feed_controller.dart';
import '../home_shell.dart';
import '../widgets/common.dart';
import '../widgets/sea_app_bar.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final accounts = context.watch<AccountsController>();
    final feed = context.read<FeedController>();

    return CustomScrollView(
      slivers: [
        const SeaSliverAppBar(title: 'Settings', icon: CrewIcons.scroll, subtitle: 'Ship\'s log'),
        SliverList.list(
          children: [
            const _Header('Feed'),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: const CrewIcon(CrewIcons.leafSwirl, color: AppColors.sea),
                    title: const Text('Demo crew'),
                    subtitle: const Text('Show sample posts alongside your accounts'),
                    value: accounts.demoMode,
                    onChanged: accounts.setDemoMode,
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const CrewIcon(CrewIcons.shuriken, color: AppColors.sea),
                    title: const Text('Refresh all feeds'),
                    onTap: () {
                      feed.refresh();
                      context.read<HomeTabs>().value = HomeTabs.feed;
                    },
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const CrewIcon(CrewIcons.kunai, color: AppColors.sea),
                    title: const Text('Clear filters'),
                    onTap: () {
                      feed.clearFilter();
                      showSnack(context, 'Filters cleared');
                    },
                  ),
                ],
              ),
            ),
            const _Header('Privacy'),
            Card(
              child: Column(
                children: [
                  const ListTile(
                    leading: Icon(Icons.lock_outline_rounded, color: AppColors.sea),
                    title: Text('Logins stay on the Confluo server'),
                    subtitle: Text(
                      'Twitch and Tumblr tokens never reach this phone. It keeps only a '
                      'session key, in the system keychain / keystore.',
                    ),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.delete_outline_rounded, color: AppColors.hatBand),
                    title: const Text('Disconnect everything', style: TextStyle(color: AppColors.hatBand)),
                    subtitle: const Text('Unlinks Twitch and Tumblr and forgets this session'),
                    onTap: () => _confirmWipe(context, accounts),
                  ),
                ],
              ),
            ),
            const _Header('About'),
            const Card(
              child: Column(
                children: [
                  ListTile(
                    leading: ConfluoLogo(size: 40),
                    title: Text('Confluo 1.0.0'),
                    subtitle: Text(
                      'Twitch and Tumblr in one feed. '
                      'NETW903 Project #1, Winter 2026.',
                    ),
                  ),
                  Divider(indent: 16, endIndent: 16),
                  ListTile(
                    leading: CrewIcon(CrewIcons.waves, color: AppColors.sea),
                    title: Text('Artwork'),
                    subtitle: Text(
                      'Original icons inspired by One Piece and Naruto. '
                      'Not affiliated with Shueisha, Toei Animation or Studio Pierrot.',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmWipe(BuildContext context, AccountsController accounts) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Disconnect everything?'),
            content: const Text(
              'Twitch and Tumblr will be unlinked and the Confluo server will forget their logins.',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.hatBand),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Disconnect'),
              ),
            ],
          ),
    );
    if (ok == true) await accounts.signOutEverywhere();
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: AppColors.slate,
        fontWeight: FontWeight.w700,
        fontSize: 12,
        letterSpacing: 1,
      ),
    ),
  );
}
