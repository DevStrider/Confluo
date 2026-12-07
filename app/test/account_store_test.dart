import 'package:confluo/services/account_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  test('the session token is kept in secure storage until cleared', () async {
    expect(await AccountStore().readSession(), isNull);
    await AccountStore().saveSession('tok');
    expect(await AccountStore().readSession(), 'tok');
    expect(await const FlutterSecureStorage().read(key: 'session_token'), 'tok');
    await AccountStore().clearSession();
    expect(await AccountStore().readSession(), isNull);
  });

  test('clearAll forgets the session and demo mode', () async {
    final store = AccountStore();
    await store.saveSession('tok');
    await store.saveDemoMode(true);
    await store.clearAll();
    expect(await store.readSession(), isNull);
    expect(await store.loadDemoMode(), isFalse);
  });
}
