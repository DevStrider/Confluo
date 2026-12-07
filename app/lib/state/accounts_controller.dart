import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../core/config/api_config.dart';
import '../models/social_account.dart';
import '../models/social_platform.dart';
import '../services/account_store.dart';
import '../services/api_client.dart';
import '../services/backend_client.dart';
import '../services/sources/demo_source.dart';

/// Opens [url] in a login browser and returns the `confluo://...` URL the
/// server redirected to at the end.
typedef WebAuthLauncher = Future<String> Function(Uri url, String callbackScheme);

Future<String> _flutterWebAuth(Uri url, String scheme) =>
    FlutterWebAuth2.authenticate(url: url.toString(), callbackUrlScheme: scheme);

/// Linked accounts (held by the Confluo server) and demo mode.
class AccountsController extends ChangeNotifier {
  AccountsController(this._store, this.backend, {WebAuthLauncher? launch})
    : _launch = launch ?? _flutterWebAuth;

  final AccountStore _store;
  final Backend backend;
  final WebAuthLauncher _launch;

  List<SocialAccount> _accounts = [];
  bool _demoMode = false;
  bool _loaded = false;
  String? _serverError;

  bool get loaded => _loaded;
  bool get demoMode => _demoMode;

  /// Why the linked accounts could not be loaded (server unreachable), if so.
  String? get serverError => _serverError;

  /// Real accounts only.
  List<SocialAccount> get connected => List.unmodifiable(_accounts);

  /// What the feed should load: real accounts plus demo ones when enabled.
  List<SocialAccount> get active => [..._accounts, if (_demoMode) ...DemoSource.demoAccounts()];

  bool get hasAnyFeed => active.isNotEmpty;

  List<SocialAccount> forPlatform(SocialPlatform p) => _accounts.where((a) => a.platform == p).toList();

  Future<void> load() async {
    try {
      _demoMode = await _store.loadDemoMode();
    } catch (e) {
      debugPrint('Could not read settings: $e');
    }
    await _reload();
    _loaded = true;
    notifyListeners();
  }

  /// Asks the server which accounts are linked. Keeps the old list when the
  /// server can't be reached.
  Future<void> _reload() async {
    try {
      await backend.ensureSession();
      final linked = await backend.me();
      final old = {for (final a in _accounts) a.id: a};
      _accounts = [
        for (final l in linked)
          old[SocialAccount.makeId(l.platform, l.username)] ??
              SocialAccount(
                id: SocialAccount.makeId(l.platform, l.username),
                platform: l.platform,
                handle: l.username,
                displayName: l.username,
                connectedAt: DateTime.now(),
              ),
      ];
      _serverError = null;
    } on ApiException catch (e) {
      _serverError = e.message;
    }
  }

  /// Retries loading the linked accounts, e.g. after the server came back.
  Future<void> retry() async {
    await _reload();
    notifyListeners();
  }

  /// Logs in with [p] in a browser through the server.
  Future<void> connect(SocialPlatform p) async {
    final token = await backend.ensureSession();
    final String result;
    try {
      result = await _launch(backend.authStartUri(p, token), ApiConfig.callbackScheme);
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') return; // the user closed the login sheet
      rethrow;
    }
    final query = Uri.parse(result).queryParameters;
    if (query['status'] != 'ok') {
      throw ApiException(ApiErrorKind.server, query['message'] ?? 'Login with ${p.label} failed.');
    }
    await _reload();
    notifyListeners();
  }

  Future<void> disconnect(SocialAccount account) async {
    await backend.disconnect(account.platform);
    _accounts.removeWhere((a) => a.platform == account.platform);
    notifyListeners();
    await _reload();
    notifyListeners();
  }

  Future<void> setDemoMode(bool value) async {
    _demoMode = value;
    await _store.saveDemoMode(value);
    notifyListeners();
  }

  /// Unlinks every account on the server and forgets the session.
  Future<void> signOutEverywhere() async {
    for (final a in _accounts) {
      try {
        await backend.disconnect(a.platform);
      } on ApiException catch (e) {
        debugPrint('Could not unlink ${a.platform.label}: $e');
      }
    }
    _accounts = [];
    _demoMode = false;
    await _store.clearAll();
    notifyListeners();
  }
}
