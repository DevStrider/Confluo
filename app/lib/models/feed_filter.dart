import 'package:material_ui/material_ui.dart';

import 'post.dart';
import 'social_platform.dart';

enum SortOrder { newestFirst, oldestFirst }

/// Filter options for the merged feed: by date, author, account, platform
/// and free text. An empty set means "no restriction".
@immutable
class FeedFilter {
  const FeedFilter({
    this.dateRange,
    this.authorKeys = const {},
    this.accountIds = const {},
    this.platforms = const {},
    this.query = '',
    this.sort = SortOrder.newestFirst,
  });

  final DateTimeRange? dateRange;
  final Set<String> authorKeys;
  final Set<String> accountIds;
  final Set<SocialPlatform> platforms;
  final String query;
  final SortOrder sort;

  static const empty = FeedFilter();

  /// Number of active restrictions (for the badge on the filter button).
  int get activeCount =>
      (dateRange != null ? 1 : 0) +
      (authorKeys.isNotEmpty ? 1 : 0) +
      (accountIds.isNotEmpty ? 1 : 0) +
      (platforms.isNotEmpty ? 1 : 0) +
      (query.trim().isNotEmpty ? 1 : 0);

  bool get isEmpty => activeCount == 0;

  bool matches(Post post) {
    final range = dateRange;
    if (range != null) {
      final start = DateUtils.dateOnly(range.start);
      final endExclusive = DateUtils.dateOnly(range.end).add(const Duration(days: 1));
      final t = post.createdAt.toLocal();
      if (t.isBefore(start) || !t.isBefore(endExclusive)) return false;
    }
    if (authorKeys.isNotEmpty && !authorKeys.contains(post.authorKey)) {
      return false;
    }
    if (accountIds.isNotEmpty && !accountIds.contains(post.accountId)) {
      return false;
    }
    if (platforms.isNotEmpty && !platforms.contains(post.platform)) {
      return false;
    }
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty &&
        !post.text.toLowerCase().contains(q) &&
        !(post.title?.toLowerCase().contains(q) ?? false) &&
        !post.authorName.toLowerCase().contains(q) &&
        !post.authorHandle.toLowerCase().contains(q)) {
      return false;
    }
    return true;
  }

  /// Filters and sorts [posts] by date/time.
  List<Post> apply(Iterable<Post> posts) {
    final result = posts.where(matches).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return sort == SortOrder.newestFirst ? result : result.reversed.toList();
  }

  FeedFilter copyWith({
    DateTimeRange? dateRange,
    bool clearDateRange = false,
    Set<String>? authorKeys,
    Set<String>? accountIds,
    Set<SocialPlatform>? platforms,
    String? query,
    SortOrder? sort,
  }) {
    return FeedFilter(
      dateRange: clearDateRange ? null : (dateRange ?? this.dateRange),
      authorKeys: authorKeys ?? this.authorKeys,
      accountIds: accountIds ?? this.accountIds,
      platforms: platforms ?? this.platforms,
      query: query ?? this.query,
      sort: sort ?? this.sort,
    );
  }
}
