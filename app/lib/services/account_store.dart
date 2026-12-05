import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/social_account.dart';

/// Persists connected accounts. Metadata goes to SharedPreferences; tokens
/// go to the OS keychain / keystore through flutter_secure_storage.
class AccountStore {
  AccountStore({FlutterSecureStorage? secure})
      : _secure = secure ?? const FlutterSecureStorage();

  final FlutterSecureStorage _secure;

  static const _accountsKey = 'accounts.v1';
  static const _demoKey = 'demoMode';
  static String _secretKey(String id) => 'secret.$id';

  Future<List<SocialAccount>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_accountsKey);
    if (raw == null) return [];
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    final accounts = <SocialAccount>[];
    for (final json in list) {
      final secretRaw = await _secure.read(key: _secretKey(json['id'] as String));
      accounts.add(SocialAccount.fromJson(
        json,
        secrets: secretRaw == null ? null : jsonDecode(secretRaw) as Map<String, dynamic>,
      ));
    }
    return accounts;
  }

  Future<void> save(List<SocialAccount> accounts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _accountsKey,
      jsonEncode([for (final a in accounts) a.toJson()]),
    );
    for (final a in accounts) {
      await _secure.write(key: _secretKey(a.id), value: jsonEncode(a.secretsToJson()));
    }
  }

  Future<void> deleteSecrets(String accountId) =>
      _secure.delete(key: _secretKey(accountId));

  Future<bool> loadDemoMode() async =>
      (await SharedPreferences.getInstance()).getBool(_demoKey) ?? false;

  Future<void> saveDemoMode(bool value) async =>
      (await SharedPreferences.getInstance()).setBool(_demoKey, value);

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accountsKey);
    await prefs.remove(_demoKey);
    await _secure.deleteAll();
  }
}
