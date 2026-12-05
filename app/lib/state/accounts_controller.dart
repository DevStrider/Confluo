import 'package:flutter/foundation.dart';

import '../models/social_account.dart';
import '../models/social_platform.dart';
import '../services/account_store.dart';
import '../services/feed_aggregator.dart';
import '../services/sources/demo_source.dart';
import '../services/sources/social_source.dart';

/// Connected accounts and demo mode.
class AccountsController extends ChangeNotifier {
  AccountsController(this._store, this.registry);

  final AccountStore _store;
  final SourceRegistry registry;

  List<SocialAccount> _accounts = [];
  bool _demoMode = false;
  bool _loaded = false;

  bool get loaded => _loaded;
  bool get demoMode => _demoMode;

  /// Real accounts only.
  List<SocialAccount> get connected => List.unmodifiable(_accounts);

  /// What the feed should load: real accounts plus demo ones when enabled.
  List<SocialAccount> get active => [
        ..._accounts,
        if (_demoMode) ...DemoSource.demoAccounts(),
      ];

  bool get hasAnyFeed => active.isNotEmpty;

  List<SocialAccount> forPlatform(SocialPlatform p) =>
      _accounts.where((a) => a.platform == p).toList();

  Future<void> load() async {
    try {
      _accounts = await _store.load();
      _demoMode = await _store.loadDemoMode();
    } catch (e) {
      debugPrint('Could not load accounts: $e');
    }
    _loaded = true;
    notifyListeners();
  }

  Future<SocialAccount> connectWithOAuth(SocialPlatform p, {String? instanceUrl}) async {
    final account = await registry[p].connectWithOAuth(instanceUrl: instanceUrl);
    await _upsert(account);
    return account;
  }

  Future<SocialAccount> connectManually(SocialPlatform p, ManualCredentials c) async {
    final account = await registry[p].connectManually(c);
    await _upsert(account);
    return account;
  }

  Future<void> disconnect(SocialAccount account) async {
    _accounts.removeWhere((a) => a.id == account.id);
    await _store.deleteSecrets(account.id);
    await _store.save(_accounts);
    notifyListeners();
  }

  /// Saves refreshed tokens returned by a feed fetch.
  Future<void> applyUpdates(List<SocialAccount> updated) async {
    if (updated.isEmpty) return;
    for (final u in updated) {
      final i = _accounts.indexWhere((a) => a.id == u.id);
      if (i >= 0) _accounts[i] = u;
    }
    await _store.save(_accounts);
  }

  Future<void> setDemoMode(bool value) async {
    _demoMode = value;
    await _store.saveDemoMode(value);
    notifyListeners();
  }

  Future<void> signOutEverywhere() async {
    _accounts = [];
    _demoMode = false;
    await _store.clearAll();
    notifyListeners();
  }

  Future<void> _upsert(SocialAccount account) async {
    _accounts
      ..removeWhere((a) => a.id == account.id)
      ..add(account);
    await _store.save(_accounts);
    notifyListeners();
  }
}
