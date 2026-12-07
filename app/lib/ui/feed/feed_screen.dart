import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/crew_icon.dart';
import '../../core/widgets/shuriken_loader.dart';
import '../../models/feed_filter.dart';
import '../../state/accounts_controller.dart';
import '../../state/feed_controller.dart';
import '../home_shell.dart';
import '../widgets/common.dart';
import '../widgets/sea_app_bar.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/shuriken_refresh.dart';
import 'filter_sheet.dart';
import 'post_card.dart';

/// Which posts already eased in (shared across rebuilds of the feed).
final _entrances = EntranceMemory();

/// Only the first screenful animates; further down, posts appear instantly.
const _animatedPosts = 8;

/// The merged timeline from every connected account, newest first.
class FeedScreen extends StatelessWidget {
  const FeedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final feed = context.watch<FeedController>();
    final accounts = context.watch<AccountsController>();
    final posts = feed.posts;

    Future<void> refresh() async {
      final summary = await feed.refresh();
      if (summary != null && context.mounted) {
        showSnack(context, summary.message, icon: CrewIcons.chakraSpiral);
      }
    }

    return CustomScrollView(
      physics: shurikenScrollPhysics,
      slivers: [
        SeaSliverAppBar(
          title: 'Confluo',
          icon: CrewIcons.shipWheel,
          subtitle: _subtitle(feed, accounts),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: feed.loading ? null : refresh,
              icon:
                  feed.loading
                      ? const ShurikenLoader(size: 20, color: AppColors.white)
                      : const CrewIcon(CrewIcons.shuriken, size: 22, color: AppColors.white),
            ),
            IconButton(
              tooltip: 'Filter',
              onPressed: () => showFilterSheet(context),
              icon: Badge(
                isLabelVisible: !feed.filter.isEmpty,
                label: Text('${feed.filter.activeCount}'),
                backgroundColor: AppColors.ninjaOrange,
                textColor: AppColors.white,
                child: const CrewIcon(CrewIcons.kunai, size: 22, color: AppColors.white),
              ),
            ),
          ],
        ),
        ShurikenRefreshControl(onRefresh: refresh),
        if (!feed.filter.isEmpty) SliverToBoxAdapter(child: _ActiveFilters(filter: feed.filter)),
        if (feed.offlineMessage ?? accounts.serverError case final message?)
          SliverToBoxAdapter(
            child: _Banner(
              icon: const CrewIcon(CrewIcons.chakraSpiral, color: AppColors.ninjaOrange),
              message: message,
              action: TextButton(onPressed: feed.loading ? null : refresh, child: const Text('Retry')),
            ),
          ),
        for (final e in feed.errors)
          SliverToBoxAdapter(
            child: _Banner(
              icon: const Icon(Icons.warning_amber_rounded, color: AppColors.ninjaOrange),
              message: e.message,
              action:
                  e.needsReconnect
                      ? TextButton(
                        onPressed: () => context.read<HomeTabs>().value = HomeTabs.accounts,
                        child: const Text('Reconnect'),
                      )
                      : null,
            ),
          ),
        if (!accounts.hasAnyFeed && accounts.offlineAtStart)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: CrewIcons.waves,
              title: 'Lost at sea',
              message: 'Your posts are on the Confluo server. Check the connection, then pull to refresh.',
            ),
          )
        else if (!accounts.hasAnyFeed)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: CrewIcons.strawHat,
              title: 'No crew aboard yet',
              message:
                  'Connect your Twitch and Tumblr accounts, '
                  'or turn on the demo crew to see how the merged feed works.',
              action: FilledButton(
                onPressed: () => context.read<HomeTabs>().value = HomeTabs.accounts,
                child: const Text('Connect accounts'),
              ),
            ),
          )
        else if (feed.loading && feed.allPosts.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: Center(child: ShurikenLoader(size: 44)))
        else if (posts.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(
              icon: feed.filter.isEmpty ? CrewIcons.ramen : CrewIcons.waves,
              title: feed.filter.isEmpty ? 'Nothing here yet' : 'No posts match',
              message:
                  feed.filter.isEmpty
                      ? 'Grab some ramen and pull to refresh.'
                      : 'Try widening the date range or clearing some filters.',
              action:
                  feed.filter.isEmpty
                      ? null
                      : OutlinedButton(onPressed: feed.clearFilter, child: const Text('Clear filters')),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 16),
            sliver: SliverList.builder(
              itemCount: posts.length,
              itemBuilder: (context, i) {
                final post = posts[i];
                // A new load or a new filter object starts a new "generation" of entrances.
                final generation =
                    '${feed.fetchedAt?.microsecondsSinceEpoch}|${identityHashCode(feed.filter)}';
                return FadeSlideIn(
                  key: ValueKey(post.key),
                  animate: i < _animatedPosts && _entrances.firstTime(generation, post.key),
                  delay: Duration(milliseconds: 40 * i.clamp(0, _animatedPosts)),
                  child: PostCard(post: post, onAuthorTap: () => feed.showOnlyAuthor(post.authorKey)),
                );
              },
            ),
          ),
      ],
    );
  }

  String _subtitle(FeedController feed, AccountsController accounts) {
    final n = accounts.active.length;
    final when = feed.fetchedAt == null ? '' : ' · updated ${DateFormat.jm().format(feed.fetchedAt!)}';
    return '${feed.posts.length} posts from $n account${n == 1 ? '' : 's'}$when';
  }
}

class _ActiveFilters extends StatelessWidget {
  const _ActiveFilters({required this.filter});

  final FeedFilter filter;

  @override
  Widget build(BuildContext context) {
    final feed = context.read<FeedController>();
    final df = DateFormat.MMMd();
    final chips = <(String, FeedFilter)>[
      if (filter.dateRange != null)
        (
          '${df.format(filter.dateRange!.start)} – ${df.format(filter.dateRange!.end)}',
          filter.copyWith(clearDateRange: true),
        ),
      if (filter.platforms.isNotEmpty)
        (filter.platforms.map((p) => p.label).join(', '), filter.copyWith(platforms: {})),
      if (filter.accountIds.isNotEmpty)
        (
          '${filter.accountIds.length} account${filter.accountIds.length == 1 ? '' : 's'}',
          filter.copyWith(accountIds: {}),
        ),
      if (filter.authorKeys.isNotEmpty)
        (_authorLabel(feed, filter.authorKeys), filter.copyWith(authorKeys: {})),
      if (filter.query.trim().isNotEmpty) ('"${filter.query.trim()}"', filter.copyWith(query: '')),
    ];

    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final (label, without) in chips)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InputChip(
                label: Text(label),
                onDeleted: () => feed.setFilter(without),
                deleteIconColor: AppColors.deepSea,
                backgroundColor: AppColors.foam,
              ),
            ),
          TextButton(onPressed: feed.clearFilter, child: const Text('Clear all')),
        ],
      ),
    );
  }

  String _authorLabel(FeedController feed, Set<String> keys) {
    if (keys.length > 1) return '${keys.length} authors';
    final match = feed.authors.where((a) => a.key == keys.first);
    return match.isEmpty ? '1 author' : match.first.name;
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.message, this.action});

  final Widget icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.ninjaOrange.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          icon,
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13.5))),
          if (action != null) action!,
        ],
      ),
    );
  }
}
