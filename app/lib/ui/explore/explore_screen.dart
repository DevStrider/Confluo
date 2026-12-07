import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/crew_icon.dart';
import '../../models/feed_filter.dart';
import '../../models/social_platform.dart';
import '../../state/feed_controller.dart';
import '../home_shell.dart';
import '../widgets/common.dart';
import '../widgets/sea_app_bar.dart';

/// Search posts and browse authors and platforms in the merged feed.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _searchFeed(FeedController feed) {
    feed.setFilter(FeedFilter(query: _search.text, sort: feed.filter.sort));
    context.read<HomeTabs>().value = HomeTabs.feed;
  }

  @override
  Widget build(BuildContext context) {
    final feed = context.watch<FeedController>();
    final counts = feed.countByPlatform;
    final q = _q.toLowerCase();
    final authors =
        feed.authors
            .where((a) => q.isEmpty || a.name.toLowerCase().contains(q) || a.handle.toLowerCase().contains(q))
            .toList();
    final matchingPosts = q.isEmpty ? 0 : FeedFilter(query: _q).apply(feed.allPosts).length;

    return CustomScrollView(
      slivers: [
        const SeaSliverAppBar(
          title: 'Explore',
          icon: CrewIcons.logPose,
          subtitle: 'Chart a course through every feed',
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (v) => setState(() => _q = v),
              onSubmitted: (_) => _searchFeed(feed),
              decoration: InputDecoration(
                hintText: 'Search posts and authors',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon:
                    _q.isEmpty
                        ? null
                        : IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed:
                              () => setState(() {
                                _search.clear();
                                _q = '';
                              }),
                        ),
              ),
            ),
          ),
        ),
        if (q.isNotEmpty)
          SliverToBoxAdapter(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.foam,
                child: Icon(Icons.article_outlined, color: AppColors.deepSea),
              ),
              title: Text('$matchingPosts post${matchingPosts == 1 ? '' : 's'} mention "$_q"'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _searchFeed(feed),
            ),
          ),
        if (q.isEmpty && counts.isNotEmpty) ...[
          const _SectionTitle('Seas you sail'),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 104,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final p in SocialPlatform.values)
                    if (counts[p] != null)
                      _PlatformTile(
                        platform: p,
                        count: counts[p]!,
                        onTap: () {
                          feed.setFilter(FeedFilter(platforms: {p}, sort: feed.filter.sort));
                          context.read<HomeTabs>().value = HomeTabs.feed;
                        },
                      ),
                ],
              ),
            ),
          ),
        ],
        _SectionTitle(q.isEmpty ? 'Most active authors' : 'Authors'),
        if (authors.isEmpty)
          const SliverToBoxAdapter(
            child: EmptyState(
              icon: CrewIcons.leafSwirl,
              title: 'No authors found',
              message: 'Refresh the feed or try another name.',
            ),
          )
        else
          SliverList.builder(
            itemCount: authors.length,
            itemBuilder: (context, i) {
              final a = authors[i];
              return ListTile(
                leading: Avatar(name: a.name, url: a.avatarUrl),
                title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  detailLine(a.name, a.handle, ['last post ${timeAgo(a.latest)}']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PlatformBadge(a.platform),
                    const SizedBox(width: 8),
                    Text('${a.postCount}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
                onTap: () {
                  feed.showOnlyAuthor(a.key);
                  context.read<HomeTabs>().value = HomeTabs.feed;
                },
              );
            },
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.abyss),
      ),
    ),
  );
}

class _PlatformTile extends StatelessWidget {
  const _PlatformTile({required this.platform, required this.count, required this.onTap});

  final SocialPlatform platform;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Material(
        color: AppColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.divider),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            width: 120,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  PlatformBadge(platform, showLabel: true),
                  Text(
                    '$count',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: AppColors.deepSea,
                    ),
                  ),
                  const Text('posts', style: TextStyle(color: AppColors.slate, fontSize: 12)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
