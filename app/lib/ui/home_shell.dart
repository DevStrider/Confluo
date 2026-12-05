import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/widgets/crew_icon.dart';
import '../state/feed_controller.dart';
import 'accounts/accounts_screen.dart';
import 'explore/explore_screen.dart';
import 'feed/feed_screen.dart';
import 'settings/settings_screen.dart';
import 'widgets/sea_nav_bar.dart';

/// Selected bottom tab; any screen can switch tabs through it.
class HomeTabs extends ValueNotifier<int> {
  HomeTabs([super.value = feed]);

  static const feed = 0;
  static const explore = 1;
  static const accounts = 2;
  static const settings = 3;
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final feed = context.read<FeedController>();
      if (feed.fetchedAt == null) feed.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = context.watch<HomeTabs>();
    final errors = context.select<FeedController, int>((f) => f.errors.length);

    return Scaffold(
      body: IndexedStack(
        index: tabs.value,
        children: const [FeedScreen(), ExploreScreen(), AccountsScreen(), SettingsScreen()],
      ),
      bottomNavigationBar: SeaNavBar(
        currentIndex: tabs.value,
        onTap: (i) => tabs.value = i,
        items: [
          const SeaNavItem(icon: CrewIcons.shipWheel, label: 'Feed'),
          const SeaNavItem(icon: CrewIcons.logPose, label: 'Explore'),
          SeaNavItem(icon: CrewIcons.strawHat, label: 'Crew', badge: errors),
          const SeaNavItem(icon: CrewIcons.scroll, label: 'Settings'),
        ],
      ),
    );
  }
}
