import 'package:confluo/services/account_store.dart';

/// In-memory store so tests don't touch the keychain.
class MemoryStore extends AccountStore {
  MemoryStore({this.demo = false, this.session});

  bool demo;
  String? session;

  @override
  Future<String?> readSession() async => session;
  @override
  Future<void> saveSession(String token) async => session = token;
  @override
  Future<void> clearSession() async => session = null;
  @override
  Future<bool> loadDemoMode() async => demo;
  @override
  Future<void> saveDemoMode(bool value) async => demo = value;
  @override
  Future<void> clearAll() async {
    session = null;
    demo = false;
  }
}
