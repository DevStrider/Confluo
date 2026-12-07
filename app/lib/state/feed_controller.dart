import 'package:flutter/foundation.dart';

import '../models/feed_filter.dart';
import '../models/post.dart';
import '../models/social_platform.dart';
import '../services/feed_aggregator.dart';
import 'accounts_controller.dart';

/// Summary of one author, for the author filter and Explore tab.
class AuthorSummary {
  const AuthorSummary({
    required this.key,
    required this.name,
    required this.handle,
    required this.platform,
    this.avatarUrl,
    required this.postCount,
    required this.latest,
  });

  final String key;
  final String name;
  final String handle;
  final SocialPlatform platform;
  final String? avatarUrl;
  final int postCount;
  final DateTime latest;
}

/// What one refresh brought in. Posts that were already in the feed (or
/// came back twice) are "shadow clones": they are skipped, never doubled.
class RefreshSummary {
  const RefreshSummary({required this.newPosts, required this.clones});

  final int newPosts;
  final int clones;

  String get message {
    final posts = '$newPosts new post${newPosts == 1 ? '' : 's'}';
    final clonesText =
        clones == 0 ? 'no shadow clones' : '$clones shadow clone${clones == 1 ? '' : 's'} dispelled';
    return '$posts · $clonesText';
  }
}

/// The merged feed plus the filter applied to it.
class FeedController extends ChangeNotifier {
  FeedController(this._aggregator, this._accounts) {
    _accounts.addListener(_onAccountsChanged);
    _lastAccountIds = _accountIds();
  }

  final FeedAggregator _aggregator;
  final AccountsController _accounts;

  List<Post> _all = [];
  List<AccountError> _errors = [];
  FeedFilter _filter = FeedFilter.empty;
  bool _loading = false;
  DateTime? _fetchedAt;
  Set<String> _lastAccountIds = {};
  String? _offlineMessage;

  bool get loading => _loading;
  List<AccountError> get errors => List.unmodifiable(_errors);
  FeedFilter get filter => _filter;
  DateTime? get fetchedAt => _fetchedAt;
  List<Post> get allPosts => List.unmodifiable(_all);

  /// True when the last refresh could not reach the Confluo server. The
  /// posts already loaded stay on screen.
  bool get offline => _offlineMessage != null;
  String? get offlineMessage => _offlineMessage;

  /// Posts after the filter, in the chosen date order.
  List<Post> get posts => _filter.apply(_all);

  /// Reloads every account. Returns null when a refresh was already running
  /// or no account could be fetched.
  Future<RefreshSummary?> refresh() async {
    if (_loading) return null;
    _loading = true;
    notifyListeners();
    try {
      final active = _accounts.active;
      final before = _all.map((p) => p.key).toSet();
      final AggregateResult result;
      try {
        result = await _aggregator.fetchAll(active);
      } on BackendUnavailable {
        _offlineMessage = offlineText;
        return null;
      }
      _offlineMessage = null;
      _all = result.posts;
      _errors = result.errors;
      _fetchedAt = result.fetchedAt;
      _dropStaleSelections();
      if (result.errors.length >= active.length) return null;

      // Server posts: the server knows what is new to this user. Demo posts
      // are counted here by comparing keys.
      final demo = result.posts.where(_isDemo).toList();
      final demoNew = demo.where((p) => !before.contains(p.key)).length;
      return RefreshSummary(
        newPosts: result.added + demoNew,
        clones:
            result.inserted +
            result.updated -
            result.added +
            result.duplicatesRemoved +
            demo.length -
            demoNew,
      );
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void setFilter(FeedFilter filter) {
    _filter = filter;
    notifyListeners();
  }

  void clearFilter() => setFilter(FeedFilter(sort: _filter.sort));

  void setQuery(String q) => setFilter(_filter.copyWith(query: q));

  void showOnlyAuthor(String authorKey) => setFilter(FeedFilter(authorKeys: {authorKey}, sort: _filter.sort));

  /// Every author seen in the feed, most active first.
  List<AuthorSummary> get authors {
    final grouped = <String, List<Post>>{};
    for (final p in _all) {
      grouped.putIfAbsent(p.authorKey, () => []).add(p);
    }
    final list = [
      for (final e in grouped.entries)
        AuthorSummary(
          key: e.key,
          name: e.value.first.authorName,
          handle: e.value.first.authorHandle,
          platform: e.value.first.platform,
          avatarUrl: e.value.first.authorAvatarUrl,
          postCount: e.value.length,
          latest: e.value.map((p) => p.createdAt).reduce((a, b) => a.isAfter(b) ? a : b),
        ),
    ];
    list.sort((a, b) {
      final c = b.postCount.compareTo(a.postCount);
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  Map<SocialPlatform, int> get countByPlatform {
    final m = <SocialPlatform, int>{};
    for (final p in _all) {
      m[p.platform] = (m[p.platform] ?? 0) + 1;
    }
    return m;
  }

  static const offlineText = 'Chakra connection lost: Confluo server unreachable. Showing saved posts.';

  bool _isDemo(Post p) => _accounts.active.any((a) => a.isDemo && a.id == p.accountId);

  Set<String> _accountIds() => _accounts.active.map((a) => a.id).toSet();

  void _onAccountsChanged() {
    final ids = _accountIds();
    if (setEquals(ids, _lastAccountIds)) return;
    _lastAccountIds = ids;
    // Drop posts of removed accounts at once, then reload.
    _all = _all.where((p) => ids.contains(p.accountId)).toList();
    _dropStaleSelections();
    notifyListeners();
    if (ids.isNotEmpty) refresh();
  }

  /// Keeps the filter from pointing at accounts or authors that are gone.
  void _dropStaleSelections() {
    final ids = _accountIds();
    final authors = _all.map((p) => p.authorKey).toSet();
    final accountIds = _filter.accountIds.where(ids.contains).toSet();
    final authorKeys = _filter.authorKeys.where(authors.contains).toSet();
    if (accountIds.length != _filter.accountIds.length || authorKeys.length != _filter.authorKeys.length) {
      _filter = _filter.copyWith(accountIds: accountIds, authorKeys: authorKeys);
    }
  }

  @override
  void dispose() {
    _accounts.removeListener(_onAccountsChanged);
    super.dispose();
  }
}
