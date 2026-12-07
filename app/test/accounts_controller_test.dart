import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/backend_client.dart';
import 'package:confluo/state/accounts_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_backend.dart';
import 'fakes/memory_store.dart';

const twitch = LinkedAccount(platform: SocialPlatform.twitch, username: 'confluo_crew');
const tumblr = LinkedAccount(platform: SocialPlatform.tumblr, username: 'confluo');

final down = ApiException(ApiErrorKind.network, 'Confluo server unreachable.');

void main() {
  late FakeBackend backend;
  late MemoryStore store;
  setUp(() {
    backend = FakeBackend();
    store = MemoryStore(session: 'tok');
  });

  AccountsController controller([Future<String> Function()? login]) =>
      AccountsController(store, backend, launch: (_, _) => login!());

  Matcher throwsMessage(String message) =>
      throwsA(isA<ApiException>().having((e) => e.message, 'message', message));

  group('load', () {
    test('lists linked accounts from the server', () async {
      backend.accounts = [twitch, tumblr];
      final c = controller();
      await c.load();
      expect(c.loaded, isTrue);
      expect(c.serverError, isNull);
      expect(c.connected.map((a) => a.id), ['twitch:confluo_crew', 'tumblr:confluo']);
      expect(c.connected.first.handle, 'confluo_crew');
      expect(c.connected.first.isDemo, isFalse);
    });

    test('with server unreachable still finishes and sets serverError', () async {
      backend.errors['ensureSession'] = down;
      store.demo = true;
      final c = controller();
      await c.load();
      expect(c.loaded, isTrue);
      expect(c.connected, isEmpty);
      expect(c.demoMode, isTrue);
      expect(c.serverError, 'Confluo server unreachable.');

      backend.errors.clear();
      backend.accounts = [twitch];
      await c.load();
      expect(c.serverError, isNull);
      expect(c.connected, hasLength(1));
    });

    test('demo mode without a session never asks the server', () async {
      store
        ..demo = true
        ..session = null;
      await controller().load();
      expect(backend.calls, isEmpty);
    });
  });

  group('connect', () {
    test('ok reloads accounts', () async {
      late Uri opened;
      final c = AccountsController(
        store,
        backend,
        launch: (url, scheme) async {
          opened = url;
          expect(scheme, 'confluo');
          backend.accounts = [twitch];
          return 'confluo://auth?platform=twitch&status=ok';
        },
      );
      expect(await c.connect(SocialPlatform.twitch), isTrue);
      expect(opened, backend.authStartUri(SocialPlatform.twitch, 'tok'));
      expect(c.connected.single.platform, SocialPlatform.twitch);
    });

    test('error surfaces the server message', () async {
      // The server writes spaces as "+".
      for (final message in ['Access%20denied', 'Access+denied']) {
        final c = controller(() async => 'confluo://auth?platform=tumblr&status=error&message=$message');
        await expectLater(c.connect(SocialPlatform.tumblr), throwsMessage('Access denied'));
        expect(c.connected, isEmpty);
      }
    });

    test('an answer without a status is an error', () {
      final c = controller(() async => 'confluo://auth');
      expect(c.connect(SocialPlatform.tumblr), throwsMessage('Tumblr login failed. Please try again.'));
    });

    test('user cancel is not an error', () async {
      final c = controller(() async => throw PlatformException(code: 'CANCELED'));
      expect(await c.connect(SocialPlatform.twitch), isFalse);
    });

    test('other browser problems are errors', () {
      final c = controller(() async => throw PlatformException(code: 'FAILED'));
      expect(c.connect(SocialPlatform.twitch), throwsMessage('Could not open the Twitch login page.'));
    });

    test('does not open the browser when the server is unreachable', () async {
      backend.errors['ensureSession'] = down;
      var opened = false;
      final c = controller(() async {
        opened = true;
        return '';
      });
      await expectLater(c.connect(SocialPlatform.twitch), throwsMessage('Confluo server unreachable.'));
      expect(opened, isFalse);
    });
  });

  group('disconnect', () {
    late AccountsController c;
    setUp(() async {
      backend.accounts = [twitch, tumblr];
      c = controller();
      await c.load();
    });

    test('calls the server and drops the account', () async {
      await c.disconnect(c.connected.first);
      expect(backend.accounts, [tumblr]);
      expect(c.connected.single.platform, SocialPlatform.tumblr);
    });

    test('keeps the account when the server is unreachable', () async {
      backend.errors['disconnect'] = down;
      await expectLater(c.disconnect(c.connected.first), throwsA(down));
      expect(c.connected, hasLength(2));
    });

    test('signOutEverywhere logs out on the server, then forgets the session', () async {
      await c.setDemoMode(true);
      await c.signOutEverywhere();
      expect(backend.accounts, isEmpty);
      expect(store.session, isNull);
      expect(c.active, isEmpty);
    });

    test('signOutEverywhere keeps the session when the server is unreachable', () async {
      backend.errors['disconnect'] = down;
      await expectLater(c.signOutEverywhere(), throwsA(down));
      expect(store.session, 'tok', reason: 'without it the logins on the server could never be removed');
      expect(c.connected, hasLength(2));
    });

    test('signOutEverywhere works when the server forgot the session', () async {
      backend.errors['disconnect'] = ApiException(ApiErrorKind.unauthorized, 'Not signed in.');
      await c.signOutEverywhere();
      expect(store.session, isNull);
      expect(c.connected, isEmpty);
    });

    test('signOutEverywhere without a session works offline', () async {
      store.session = null;
      backend.errors['disconnect'] = down;
      await c.signOutEverywhere();
      expect(c.active, isEmpty);
    });
  });
}
