import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/backend_client.dart';
import 'package:confluo/state/accounts_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_backend.dart';
import 'fakes/memory_store.dart';

void main() {
  late FakeBackend backend;
  late MemoryStore store;
  final launched = <Uri>[];

  AccountsController controller(Future<String> Function() result) => AccountsController(
    store,
    backend,
    launch: (url, scheme) {
      expect(scheme, 'confluo');
      launched.add(url);
      return result();
    },
  );

  setUp(() {
    backend = FakeBackend();
    store = MemoryStore();
    launched.clear();
  });

  test('load lists linked accounts from the server', () async {
    backend.accounts = [const LinkedAccount(platform: SocialPlatform.twitch, username: 'confluo_crew')];
    final c = controller(() async => '');
    await c.load();
    expect(c.loaded, isTrue);
    expect(c.connected.single.platform, SocialPlatform.twitch);
    expect(c.connected.single.handle, 'confluo_crew');
    expect(c.serverError, isNull);
  });

  test('load with server unreachable still finishes and sets serverError', () async {
    backend.sessionError = ApiException(ApiErrorKind.network, 'Confluo server unreachable.');
    final c = controller(() async => '');
    await c.load();
    expect(c.loaded, isTrue);
    expect(c.connected, isEmpty);
    expect(c.serverError, 'Confluo server unreachable.');
  });

  test('connect ok reloads accounts', () async {
    final c = controller(() async {
      backend.accounts = [const LinkedAccount(platform: SocialPlatform.twitch, username: 'crew')];
      return 'confluo://auth?platform=twitch&status=ok';
    });
    await c.load();
    await c.connect(SocialPlatform.twitch);
    expect(launched.single.path, '/auth/twitch/start');
    expect(launched.single.queryParameters['session'], 'tok');
    expect(c.forPlatform(SocialPlatform.twitch), hasLength(1));
  });

  test('connect error surfaces the server message', () async {
    final c = controller(() async => 'confluo://auth?platform=tumblr&status=error&message=Access%20denied');
    await c.load();
    expect(
      () => c.connect(SocialPlatform.tumblr),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Access denied')),
    );
  });

  test('user cancel is not an error', () async {
    final c = controller(() async => throw PlatformException(code: 'CANCELED'));
    await c.load();
    await c.connect(SocialPlatform.twitch);
    expect(c.connected, isEmpty);
  });

  test('disconnect calls the server and drops the account', () async {
    backend.accounts = [
      const LinkedAccount(platform: SocialPlatform.twitch, username: 'crew'),
      const LinkedAccount(platform: SocialPlatform.tumblr, username: 'confluo'),
    ];
    final c = controller(() async => '');
    await c.load();
    await c.disconnect(c.forPlatform(SocialPlatform.twitch).single);
    expect(backend.disconnected, [SocialPlatform.twitch]);
    expect(c.connected.map((a) => a.platform), [SocialPlatform.tumblr]);
  });
}
