import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/crew_icon.dart';
import '../../models/feed_filter.dart';
import '../../models/social_platform.dart';
import '../../state/accounts_controller.dart';
import '../../state/feed_controller.dart';
import '../widgets/common.dart';

Future<void> showFilterSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const FractionallySizedBox(heightFactor: 0.9, child: FilterSheet()),
  );
}

enum _DatePreset { any, today, week, month, custom }

/// Filter by date, platform, account and author, and pick the sort order.
/// Edits a local copy and applies it on "Show posts".
class FilterSheet extends StatefulWidget {
  const FilterSheet({super.key});

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late FeedFilter _f = context.read<FeedController>().filter;
  String _authorSearch = '';

  _DatePreset get _preset {
    final r = _f.dateRange;
    if (r == null) return _DatePreset.any;
    final today = DateUtils.dateOnly(DateTime.now());
    if (DateUtils.isSameDay(r.end, today)) {
      final days = today.difference(DateUtils.dateOnly(r.start)).inDays;
      if (days == 0) return _DatePreset.today;
      if (days == 6) return _DatePreset.week;
      if (days == 29) return _DatePreset.month;
    }
    return _DatePreset.custom;
  }

  void _setPreset(_DatePreset p) async {
    final today = DateUtils.dateOnly(DateTime.now());
    DateTimeRange? range;
    switch (p) {
      case _DatePreset.any:
        range = null;
      case _DatePreset.today:
        range = DateTimeRange(start: today, end: today);
      case _DatePreset.week:
        range = DateTimeRange(start: today.subtract(const Duration(days: 6)), end: today);
      case _DatePreset.month:
        range = DateTimeRange(start: today.subtract(const Duration(days: 29)), end: today);
      case _DatePreset.custom:
        range = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2006),
          lastDate: today,
          initialDateRange: _f.dateRange,
        );
        if (range == null) return;
    }
    setState(() => _f = _f.copyWith(dateRange: range, clearDateRange: range == null));
  }

  Set<T> _toggle<T>(Set<T> s, T v) => s.contains(v) ? ({...s}..remove(v)) : {...s, v};

  @override
  Widget build(BuildContext context) {
    final feed = context.watch<FeedController>();
    final accounts = context.watch<AccountsController>().active;
    final platforms =
        {for (final a in accounts) a.platform}.toList()..sort((a, b) => a.index.compareTo(b.index));
    final q = _authorSearch.toLowerCase();
    final authors =
        feed.authors
            .where((a) => q.isEmpty || a.name.toLowerCase().contains(q) || a.handle.toLowerCase().contains(q))
            .toList();
    final matching = _f.apply(feed.allPosts).length;
    final df = DateFormat.yMMMd();

    Widget section(String title, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.abyss),
          ),
          const Spacer(),
          if (trailing != null) trailing,
        ],
      ),
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              const CrewIcon(CrewIcons.kunai, color: AppColors.sea),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Filter the feed',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _f = FeedFilter(sort: _f.sort)),
                child: const Text('Reset'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              section('Order'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SegmentedButton<SortOrder>(
                  segments: const [
                    ButtonSegment(
                      value: SortOrder.newestFirst,
                      label: Text('Newest first'),
                      icon: Icon(Icons.arrow_downward_rounded),
                    ),
                    ButtonSegment(
                      value: SortOrder.oldestFirst,
                      label: Text('Oldest first'),
                      icon: Icon(Icons.arrow_upward_rounded),
                    ),
                  ],
                  selected: {_f.sort},
                  onSelectionChanged: (s) => setState(() => _f = _f.copyWith(sort: s.first)),
                ),
              ),
              section('Date'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (p, label) in [
                      (_DatePreset.any, 'Any time'),
                      (_DatePreset.today, 'Today'),
                      (_DatePreset.week, 'Last 7 days'),
                      (_DatePreset.month, 'Last 30 days'),
                      (
                        _DatePreset.custom,
                        _preset == _DatePreset.custom
                            ? '${df.format(_f.dateRange!.start)} – ${df.format(_f.dateRange!.end)}'
                            : 'Pick dates…',
                      ),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _preset == p,
                        onSelected: (_) => _setPreset(p),
                      ),
                  ],
                ),
              ),
              if (platforms.length > 1) ...[
                section('Platforms'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in platforms)
                        FilterChip(
                          avatar: CircleAvatar(backgroundColor: p.brandColor, radius: 5),
                          label: Text(p.label),
                          selected: _f.platforms.contains(p),
                          onSelected:
                              (_) => setState(
                                () => _f = _f.copyWith(platforms: _toggle<SocialPlatform>(_f.platforms, p)),
                              ),
                        ),
                    ],
                  ),
                ),
              ],
              section('Accounts'),
              for (final a in accounts)
                CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  value: _f.accountIds.contains(a.id),
                  onChanged:
                      (_) => setState(() => _f = _f.copyWith(accountIds: _toggle(_f.accountIds, a.id))),
                  secondary: Avatar(name: a.displayName, size: 34),
                  title: Text(a.handle, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(a.isDemo ? '${a.platform.label} · demo' : a.platform.label),
                ),
              section(
                'Authors',
                trailing:
                    _f.authorKeys.isEmpty
                        ? null
                        : Text(
                          '${_f.authorKeys.length} selected',
                          style: const TextStyle(color: AppColors.slate),
                        ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search authors',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _authorSearch = v),
                ),
              ),
              if (authors.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No authors yet. Refresh the feed first.',
                    style: TextStyle(color: AppColors.slate),
                  ),
                ),
              for (final a in authors.take(60))
                CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  value: _f.authorKeys.contains(a.key),
                  onChanged:
                      (_) => setState(() => _f = _f.copyWith(authorKeys: _toggle(_f.authorKeys, a.key))),
                  secondary: Avatar(name: a.name, url: a.avatarUrl, size: 34),
                  title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    detailLine(a.name, a.handle, ['${a.postCount} post${a.postCount == 1 ? '' : 's'}']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  feed.setFilter(_f);
                  Navigator.pop(context);
                },
                child: Text('Show $matching post${matching == 1 ? '' : 's'}'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
