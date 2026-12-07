import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/motion.dart';
import '../core/widgets/crew_icon.dart';
import '../core/widgets/waves.dart';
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

/// The four tabs side by side: swipe between them, or tap the tab bar and
/// the page slides there the same way. Every tab keeps its state and scroll
/// position. Only tabs on screen run their animations: one at rest, two
/// during a swipe, whose headers then show one continuous sea.
/// [position] follows the page live (1.5 = halfway between tab 1 and 2),
/// which is what moves the orange wave in the tab bar.
class TabStack extends StatefulWidget {
  const TabStack({
    super.key,
    required this.index,
    required this.onChanged,
    required this.children,
    this.position,
  });

  final int index;
  final ValueChanged<int> onChanged;
  final List<Widget> children;
  final ValueNotifier<double>? position;

  @override
  State<TabStack> createState() => _TabStackState();
}

class _TabStackState extends State<TabStack> {
  late final PageController _pages = PageController(initialPage: widget.index)..addListener(_publish);

  late final ValueNotifier<double> _page = ValueNotifier(widget.index.toDouble());

  /// Set while sliding to a tapped tab, so the tabs passed on the way aren't reported.
  int? _slidingTo;

  void _publish() {
    if (!_pages.hasClients || _pages.page == null) return;
    _page.value = _pages.page!;
    widget.position?.value = _pages.page!;
  }

  @override
  void didUpdateWidget(TabStack old) {
    super.didUpdateWidget(old);
    final current = _pages.hasClients ? _pages.page?.round() : null;
    if (widget.index != old.index && current != widget.index && _slidingTo != widget.index) {
      _slideTo(widget.index);
    }
  }

  Future<void> _slideTo(int index) async {
    _slidingTo = index;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduceMotion) {
      _pages.jumpToPage(index);
    } else {
      await _pages.animateToPage(index, duration: Motion.medium, curve: Motion.move);
    }
    if (mounted && _slidingTo == index) _slidingTo = null;
  }

  @override
  void dispose() {
    _pages.dispose();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageView(
      controller: _pages,
      onPageChanged: (i) {
        if (_slidingTo == null) widget.onChanged(i); // a swipe, not a tap
      },
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _KeepAlive(
            child: ValueListenableBuilder<double>(
              valueListenable: _page,
              // Just under 1, so rounding at rest can't leave a neighbour running.
              builder: (context, page, child) => TickerMode(enabled: (page - i).abs() < 0.999, child: child!),
              child: SeaPage(page: i, child: widget.children[i]),
            ),
          ),
      ],
    );
  }
}

/// Keeps a tab alive (state, scroll position) when it is swiped off screen.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// Live page position, shared by the pages and the tab bar's orange wave.
  late final ValueNotifier<double> _position = ValueNotifier(context.read<HomeTabs>().value.toDouble());

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final feed = context.read<FeedController>();
      if (feed.fetchedAt == null) feed.refresh(retryServer: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = context.watch<HomeTabs>();
    final errors = context.select<FeedController, int>((f) => f.errors.length);

    return Scaffold(
      body: TabStack(
        index: tabs.value,
        position: _position,
        onChanged: (i) => tabs.value = i,
        children: const [FeedScreen(), ExploreScreen(), AccountsScreen(), SettingsScreen()],
      ),
      bottomNavigationBar: SeaNavBar(
        currentIndex: tabs.value,
        position: _position,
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
