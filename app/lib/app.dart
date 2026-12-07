import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/motion.dart';
import 'core/widgets/crew_icon.dart';
import 'core/widgets/waves.dart';
import 'services/account_store.dart';
import 'services/backend_client.dart';
import 'services/feed_aggregator.dart';
import 'services/sources/demo_source.dart';
import 'state/accounts_controller.dart';
import 'state/feed_controller.dart';
import 'ui/home_shell.dart';
import 'ui/welcome_screen.dart';

class ConfluoApp extends StatelessWidget {
  const ConfluoApp({super.key, this.store, this.backend, this.demo});

  /// Overridable for tests.
  final AccountStore? store;
  final Backend? backend;
  final DemoSource? demo;

  @override
  Widget build(BuildContext context) {
    final store = this.store ?? AccountStore();
    final backend = this.backend ?? BackendClient(store: store);
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AccountsController(store, backend)..load()),
        ChangeNotifierProvider(
          create:
              (ctx) => FeedController(
                FeedAggregator(backend, demo ?? DemoSource()),
                ctx.read<AccountsController>(),
              ),
        ),
        ChangeNotifierProvider(create: (_) => HomeTabs()),
      ],
      child: MaterialApp(
        title: 'Confluo',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const _Root(),
      ),
    );
  }
}

/// Splash while accounts load, then Welcome (nothing connected) or Home.
class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool _skipWelcome = false;

  @override
  Widget build(BuildContext context) {
    final accounts = context.watch<AccountsController>();
    final Widget child;
    if (!accounts.loaded) {
      child = const _Splash();
    } else if (!accounts.hasAnyFeed && !accounts.offlineAtStart && !_skipWelcome) {
      child = WelcomeScreen(
        onConnect: () {
          context.read<HomeTabs>().value = HomeTabs.accounts;
          setState(() => _skipWelcome = true);
        },
      );
    } else {
      child = const HomeShell();
    }
    return AnimatedSwitcher(
      duration: Motion.medium,
      switchInCurve: Motion.enter,
      switchOutCurve: Motion.exit,
      transitionBuilder:
          (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(scale: Tween(begin: 0.98, end: 1.0).animate(animation), child: child),
          ),
      child: child,
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.white,
      body: Stack(
        children: [
          Center(child: ConfluoLogo(size: 120)),
          Positioned(left: 0, right: 0, bottom: 0, child: AnimatedSea(height: 120)),
        ],
      ),
    );
  }
}
