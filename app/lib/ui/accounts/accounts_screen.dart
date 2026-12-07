import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/crew_icon.dart';
import '../../models/social_account.dart';
import '../../models/social_platform.dart';
import '../../state/accounts_controller.dart';
import '../../state/feed_controller.dart';
import '../widgets/common.dart';
import '../widgets/sea_app_bar.dart';
import 'connect_sheet.dart';

/// The "crew": one card per network with its connected accounts.
class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  static const _descriptions = {
    SocialPlatform.twitch: 'VODs and clips from channels you follow',
    SocialPlatform.tumblr: 'Your dashboard: blogs you follow',
  };

  @override
  Widget build(BuildContext context) {
    final accounts = context.watch<AccountsController>();
    final errors = context.watch<FeedController>().errors;

    return CustomScrollView(
      slivers: [
        SeaSliverAppBar(
          title: 'Crew',
          icon: CrewIcons.strawHat,
          subtitle:
              '${accounts.connected.length} account${accounts.connected.length == 1 ? '' : 's'} connected',
        ),
        if (accounts.serverError != null)
          SliverToBoxAdapter(
            child: Card(
              color: const Color(0xFFFFF4E5),
              child: ListTile(
                leading: const CrewIcon(CrewIcons.chakraSpiral, color: AppColors.ninjaOrange, size: 28),
                title: const Text('Confluo server unreachable'),
                subtitle: Text(accounts.serverError!),
                trailing: TextButton(onPressed: accounts.retry, child: const Text('Retry')),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Card(
            color: AppColors.foam,
            child: SwitchListTile(
              secondary: const CrewIcon(CrewIcons.leafSwirl, color: AppColors.deepSea, size: 28),
              title: const Text('Demo crew', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Sample Twitch and Tumblr posts. No login needed.'),
              value: accounts.demoMode,
              onChanged: accounts.setDemoMode,
            ),
          ),
        ),
        SliverList.list(
          children: [
            for (final p in SocialPlatform.values)
              _PlatformCard(
                platform: p,
                description: _descriptions[p]!,
                accounts: accounts.forPlatform(p),
                errorIds: {
                  for (final e in errors)
                    if (e.needsReconnect) e.account.id,
                },
              ),
            const SizedBox(height: 24),
          ],
        ),
      ],
    );
  }
}

class _PlatformCard extends StatelessWidget {
  const _PlatformCard({
    required this.platform,
    required this.description,
    required this.accounts,
    required this.errorIds,
  });

  final SocialPlatform platform;
  final String description;
  final List<SocialAccount> accounts;
  final Set<String> errorIds;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: platform.brandColor.withValues(alpha: 0.12),
                child: Text(
                  platform.short,
                  style: TextStyle(color: platform.brandColor, fontWeight: FontWeight.w900),
                ),
              ),
              title: Text(platform.label, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(description),
              trailing:
                  accounts.isEmpty
                      ? FilledButton.tonal(
                        onPressed: () => showConnectSheet(context, platform),
                        child: const Text('Log in'),
                      )
                      : null,
            ),
            for (final a in accounts) _AccountRow(account: a, needsReconnect: errorIds.contains(a.id)),
          ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account, required this.needsReconnect});

  final SocialAccount account;
  final bool needsReconnect;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 32, right: 8),
      leading: Avatar(name: account.displayName, url: account.avatarUrl, size: 36),
      title: Text(account.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        needsReconnect ? 'Login expired, reconnect' : account.handle,
        style: TextStyle(color: needsReconnect ? AppColors.hatBand : AppColors.slate),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (needsReconnect)
            IconButton(
              tooltip: 'Reconnect',
              icon: const Icon(Icons.refresh_rounded, color: AppColors.hatBand),
              onPressed: () => showConnectSheet(context, account.platform),
            ),
          IconButton(
            tooltip: 'Disconnect',
            icon: const Icon(Icons.link_off_rounded, color: AppColors.slate),
            onPressed: () => _confirmDisconnect(context),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDisconnect(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text('Disconnect ${account.platform.label}?'),
            content: Text(
              '${account.handle} will be removed from your feed and the Confluo server will forget its login.',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Disconnect')),
            ],
          ),
    );
    if (ok == true && context.mounted) {
      await context.read<AccountsController>().disconnect(account);
      if (context.mounted) showSnack(context, '${account.handle} disconnected');
    }
  }
}
