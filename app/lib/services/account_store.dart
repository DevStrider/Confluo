import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the app remembers between starts: the session token for the Confluo
/// server (in the OS keychain / keystore) and whether demo mode is on. The
/// Twitch and Tumblr tokens stay on the server.
class AccountStore {
  AccountStore({FlutterSecureStorage? secure}) : _secure = secure ?? const FlutterSecureStorage();

  final FlutterSecureStorage _secure;

  static const _sessionKey = 'session_token';
  static const _demoKey = 'demoMode';

  Future<String?> readSession() => _secure.read(key: _sessionKey);

  Future<void> saveSession(String token) => _secure.write(key: _sessionKey, value: token);

  Future<void> clearSession() => _secure.delete(key: _sessionKey);

  Future<bool> loadDemoMode() async => (await SharedPreferences.getInstance()).getBool(_demoKey) ?? false;

  Future<void> saveDemoMode(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_demoKey, value);

  Future<void> clearAll() async {
    await (await SharedPreferences.getInstance()).remove(_demoKey);
    await _secure.deleteAll();
  }
}
