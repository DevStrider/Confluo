import 'package:confluo/models/social_platform.dart';
import 'package:confluo/services/api_client.dart';
import 'package:confluo/services/backend_client.dart';
import 'package:confluo/services/feed_aggregator.dart';
import 'package:confluo/services/sources/demo_source.dart';
import 'package:confluo/state/accounts_controller.dart';
import 'package:confluo/state/feed_controller.dart';
import 'package:confluo/ui/accounts/accounts_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'fakes/fake_backend.dart';
import 'fakes/memory_store.dart';

void main() {
  late FakeBackend backend;
  setUp(() => backend = FakeBackend());

  Future<void> pumpCrew(WidgetTester t, {Future<String> Function()? login}) async {
    final accounts = AccountsController(MemoryStore(session: 'tok'), backend, launch: (_, _) => login!());
    await accounts.load();
    await t.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: accounts),
          ChangeNotifierProvider(
            create:
                (_) => FeedController(FeedAggregator(backend, DemoSource(latency: Duration.zero)), accounts),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: AccountsScreen())),
      ),
    );
  }

  // The sea in the app bar never stops moving, so pumpAndSettle would hang.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> logInWithTwitch(WidgetTester t) async {
    await t.tap(find.text('Connect').first);
    await settle(t);
    await t.tap(find.text('Log in with Twitch'));
    await settle(t);
  }

  testWidgets('logging in closes the sheet and shows the username', (t) async {
    await pumpCrew(
      t,
      login: () async {
        backend.accounts = [const LinkedAccount(platform: SocialPlatform.twitch, username: 'zoro')];
        return 'confluo://auth?platform=twitch&status=ok';
      },
    );
    await logInWithTwitch(t);
    expect(find.text('Log in with Twitch'), findsNothing);
    expect(find.text('Twitch connected'), findsOneWidget);
    expect(find.text('zoro'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget, reason: 'one account per platform: only Tumblr is left');
  });

  testWidgets('a failed login shows why in the sheet', (t) async {
    await pumpCrew(t, login: () async => 'confluo://auth?platform=twitch&status=error&message=Access+denied');
    await logInWithTwitch(t);
    expect(find.text('Access denied'), findsOneWidget);
    expect(find.text('Log in with Twitch'), findsOneWidget);
  });

  testWidgets('cancelling leaves the sheet open without a message', (t) async {
    await pumpCrew(t, login: () async => throw PlatformException(code: 'CANCELED'));
    await logInWithTwitch(t);
    expect(find.text('Log in with Twitch'), findsOneWidget);
    expect(find.text('Twitch connected'), findsNothing);
  });

  testWidgets('logging in again after an expired login refreshes the feed', (t) async {
    backend
      ..accounts = [const LinkedAccount(platform: SocialPlatform.twitch, username: 'zoro')]
      ..refreshResult = const RefreshResult(
        inserted: 0,
        updated: 0,
        added: 0,
        errors: [
          PlatformRefreshError(platform: SocialPlatform.twitch, code: 'reconnect', message: 'Expired.'),
        ],
      );
    await pumpCrew(t, login: () async => 'confluo://auth?platform=twitch&status=ok');
    await t.element(find.byType(AccountsScreen)).read<FeedController>().refresh();
    await settle(t);
    expect(find.text('Login expired, reconnect'), findsOneWidget);

    backend.refreshResult = const RefreshResult(inserted: 0, updated: 0, added: 0);
    await t.tap(find.byTooltip('Reconnect'));
    await settle(t);
    await t.tap(find.text('Log in with Twitch'));
    await settle(t);
    expect(find.text('Login expired, reconnect'), findsNothing);
  });

  testWidgets('server unreachable shows a message and can be retried', (t) async {
    backend.errors['ensureSession'] = ApiException(ApiErrorKind.network, 'Confluo server unreachable.');
    await pumpCrew(t);
    expect(find.text('Confluo server unreachable.'), findsOneWidget);
    backend.errors.clear();
    await t.tap(find.text('Retry'));
    await settle(t);
    expect(find.text('Confluo server unreachable.'), findsNothing);
  });

  testWidgets('a failed disconnect says so and keeps the account', (t) async {
    backend
      ..accounts = [const LinkedAccount(platform: SocialPlatform.twitch, username: 'zoro')]
      ..errors['disconnect'] = ApiException(ApiErrorKind.network, 'Confluo server unreachable.');
    await pumpCrew(t);
    await t.tap(find.byTooltip('Disconnect'));
    await settle(t);
    await t.tap(find.text('Disconnect'));
    await settle(t);
    expect(find.text('Confluo server unreachable.'), findsOneWidget);
    expect(find.text('zoro'), findsWidgets);
  });
}
