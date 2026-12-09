import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../core/config/api_config.dart';
import '../models/social_account.dart';
import '../models/social_platform.dart';
import '../services/account_store.dart';
import '../services/api_client.dart';
import '../services/backend_client.dart';
import '../services/login_tunnel.dart';
import '../services/sources/demo_source.dart';

/// Opens [url] in a browser sheet and returns the `callbackScheme://...` URL
/// the login ends on.
typedef WebAuthLauncher = Future<String> Function(Uri url, String callbackScheme);

Future<String> _openBrowser(Uri url, String callbackScheme) async {
  final tunnel = await LoginTunnel.open(url);
  try {
    return await FlutterWebAuth2.authenticate(
      url: (tunnel?.url ?? url).toString(),
      callbackUrlScheme: callbackScheme,
    );
  } finally {
    await tunnel?.close();
  }
}

/// The accounts linked on the Confluo server, and demo mode.
class AccountsController extends ChangeNotifier {
  AccountsController(this._store, this._backend, {WebAuthLauncher? launch})
    : _launch = launch ?? _openBrowser;

  final AccountStore _store;
  final Backend _backend;
  final WebAuthLauncher _launch;

  List<SocialAccount> _accounts = [];
  bool _demoMode = false;
  bool _loaded = false;
  String? _serverError;
  bool _hadSession = false;

  bool get loaded => _loaded;
  bool get demoMode => _demoMode;

  /// Why the linked accounts could not be loaded, or null.
  String? get serverError => _serverError;

  /// Someone used this app with the server before, but their accounts can't
  /// be loaded right now.
  bool get offlineAtStart => _serverError != null && _hadSession;

  /// Real accounts only.
  List<SocialAccount> get connected => List.unmodifiable(_accounts);

  /// What the feed should load: real accounts plus demo ones when enabled.
  List<SocialAccount> get active => [..._accounts, if (_demoMode) ...DemoSource.demoAccounts()];

  bool get hasAnyFeed => active.isNotEmpty;

  List<SocialAccount> forPlatform(SocialPlatform p) => _accounts.where((a) => a.platform == p).toList();

  /// Runs at app start, and again when the user retries after [serverError].
  Future<void> load() async {
    _serverError = null;
    try {
      _demoMode = await _store.loadDemoMode();
      _hadSession = await _store.readSession() != null;
      // Someone who only uses the demo doesn't need the server.
      if (!_demoMode || _hadSession) {
        await _backend.ensureSession();
        await _loadAccounts();
      }
    } on ApiException catch (e) {
      _serverError = e.message;
    } catch (e) {
      debugPrint('Could not load accounts: $e');
      _serverError = 'Could not load your accounts.';
    }
    _loaded = true;
    notifyListeners();
  }

  /// Logs in to [p] in a browser sheet. Returns false when the user closed
  /// the sheet; throws an [ApiException] when the login failed.
  Future<bool> connect(SocialPlatform p) async {
    final token = await _backend.ensureSession();
    final String result;
    try {
      result = await _launch(_backend.authStartUri(p, token), ApiConfig.callbackScheme);
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') return false;
      debugPrint('Login browser failed: $e');
      throw ApiException(ApiErrorKind.server, 'Could not open the ${p.label} login page.');
    }

    final params = Uri.parse(result).queryParameters;
    if (params['status'] != 'ok') {
      throw ApiException(
        ApiErrorKind.server,
        params['message'] ?? '${p.label} login failed. Please try again.',
      );
    }
    await _loadAccounts();
    _serverError = null;
    notifyListeners();
    return true;
  }

  Future<void> disconnect(SocialAccount account) async {
    await _backend.disconnect(account.platform);
    _accounts = _accounts.where((a) => a.id != account.id).toList();
    notifyListeners();
  }

  Future<void> setDemoMode(bool value) async {
    _demoMode = value;
    await _store.saveDemoMode(value);
    notifyListeners();
  }

  /// Logs out of every platform on the server, then forgets the session.
  /// Throws, and keeps everything, when the server can't be reached: without
  /// the session, the logins stored there could never be removed.
  Future<void> signOutEverywhere() async {
    if (await _store.readSession() != null) {
      try {
        for (final p in SocialPlatform.values) {
          await _backend.disconnect(p);
        }
      } on ApiException catch (e) {
        // The server doesn't know this session, so it has no logins for it.
        if (e.kind != ApiErrorKind.unauthorized) rethrow;
      }
    }
    await _store.clearAll();
    _accounts = [];
    _demoMode = false;
    _serverError = null;
    notifyListeners();
  }

  Future<void> _loadAccounts() async {
    _accounts = [
      for (final a in await _backend.me())
        SocialAccount(
          id: SocialAccount.makeId(a.platform, a.username),
          platform: a.platform,
          handle: a.username,
          displayName: a.username,
          connectedAt: DateTime.now(),
        ),
    ];
  }
}
