import 'package:confluo/core/theme/motion.dart';
import 'package:confluo/core/widgets/waves.dart';
import 'package:confluo/ui/home_shell.dart';
import 'package:confluo/ui/widgets/fade_slide_in.dart';
import 'package:confluo/ui/widgets/sea_nav_bar.dart';
import 'package:confluo/core/widgets/crew_icon.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Widget wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(data: MediaQueryData(disableAnimations: reduceMotion), child: Scaffold(body: child)),
);

double opacityOf(WidgetTester t, Finder f) =>
    t.widget<Opacity>(find.descendant(of: f, matching: find.byType(Opacity)).first).opacity;

void main() {
  testWidgets('waves are drawn on their own layer', (t) async {
    await t.pumpWidget(wrap(const AnimatedSea(height: 40)));
    expect(
      find.descendant(of: find.byType(AnimatedSea), matching: find.byType(RepaintBoundary)),
      findsWidgets,
    );
  });

  testWidgets('FadeSlideIn starts hidden and eases in', (t) async {
    await t.pumpWidget(wrap(const FadeSlideIn(child: Text('post'))));
    final f = find.byType(FadeSlideIn);
    expect(opacityOf(t, f), 0);
    await t.pump(Motion.medium ~/ 2);
    final mid = opacityOf(t, f);
    expect(mid, greaterThan(0.5), reason: 'ease-out: more than half visible at half time');
    expect(mid, lessThan(1));
    await t.pumpAndSettle();
    expect(opacityOf(t, f), 1);
  });

  testWidgets('FadeSlideIn waits for its delay', (t) async {
    await t.pumpWidget(wrap(const FadeSlideIn(delay: Duration(milliseconds: 100), child: Text('post'))));
    await t.pump(const Duration(milliseconds: 90));
    expect(opacityOf(t, find.byType(FadeSlideIn)), 0);
    await t.pumpAndSettle();
    expect(opacityOf(t, find.byType(FadeSlideIn)), 1);
  });

  testWidgets('FadeSlideIn with animate:false shows at once', (t) async {
    await t.pumpWidget(wrap(const FadeSlideIn(animate: false, child: Text('post'))));
    expect(opacityOf(t, find.byType(FadeSlideIn)), 1);
  });

  testWidgets('reduce motion shows content at once', (t) async {
    await t.pumpWidget(wrap(const FadeSlideIn(child: Text('post')), reduceMotion: true));
    expect(opacityOf(t, find.byType(FadeSlideIn)), 1);
  });

  test('entrance memory animates a post once per feed load', () {
    final m = EntranceMemory();
    expect(m.firstTime('load1', 'x:1'), isTrue);
    expect(m.firstTime('load1', 'x:1'), isFalse, reason: 'scrolling back must not replay');
    expect(m.firstTime('load2', 'x:1'), isTrue, reason: 'a new load or filter animates again');
  });

  testWidgets('swiping moves between tabs and reports the new index', (t) async {
    var index = 0;
    await t.pumpWidget(
      StatefulBuilder(
        builder:
            (context, setState) => wrap(
              TabStack(
                index: index,
                onChanged: (i) => setState(() => index = i),
                children: const [Center(child: Text('feed')), Center(child: Text('explore'))],
              ),
            ),
      ),
    );
    expect(find.text('feed'), findsOneWidget);
    await t.fling(find.text('feed'), const Offset(-400, 0), 1500);
    await t.pumpAndSettle();
    expect(index, 1);
    expect(find.text('explore'), findsOneWidget);
  });

  testWidgets('tapping a far tab slides there without reporting the tabs in between', (t) async {
    final reported = <int>[];
    final position = ValueNotifier<double>(0);
    Widget tabs(int i) => wrap(
      TabStack(
        index: i,
        position: position,
        onChanged: reported.add,
        children: const [Text('t0'), Text('t1'), Text('t2')],
      ),
    );
    await t.pumpWidget(tabs(0));
    await t.pumpWidget(tabs(2));
    await t.pump(Motion.medium ~/ 2);
    expect(position.value, greaterThan(0.2), reason: 'it slides');
    expect(position.value, lessThan(1.8), reason: 'not a snap');
    await t.pumpAndSettle();
    expect(position.value, 2);
    expect(find.text('t2'), findsOneWidget);
    expect(reported, isEmpty, reason: 'the tab bar already shows the tapped tab');
    final modes = t.widgetList<TickerMode>(
      find.descendant(
        of: find.byType(TabStack),
        matching: find.byType(TickerMode, skipOffstage: false),
        skipOffstage: false,
      ),
    );
    expect(modes.where((m) => m.enabled).length, 1, reason: 'only the visible tab animates');
  });

  testWidgets('a tab keeps its state after swiping away and back', (t) async {
    var index = 0;
    await t.pumpWidget(
      StatefulBuilder(
        builder:
            (context, setState) => wrap(
              TabStack(
                index: index,
                onChanged: (i) => setState(() => index = i),
                children: [
                  ListView(
                    children: [for (var i = 0; i < 60; i++) SizedBox(height: 50, child: Text('row $i'))],
                  ),
                  const Center(child: Text('explore')),
                ],
              ),
            ),
      ),
    );
    await t.drag(find.byType(ListView), const Offset(0, -1000));
    await t.pumpAndSettle();
    expect(find.text('row 0'), findsNothing);
    await t.fling(find.byType(ListView), const Offset(-400, 0), 1500);
    await t.pumpAndSettle();
    await t.fling(find.text('explore'), const Offset(400, 0), 1500);
    await t.pumpAndSettle();
    expect(index, 0);
    expect(find.text('row 0'), findsNothing, reason: 'scroll position kept');
  });

  testWidgets('the orange wave glides with the page position', (t) async {
    final position = ValueNotifier<double>(0);
    await t.pumpWidget(
      wrap(
        Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: 400,
            child: SeaNavBar(
              currentIndex: 0,
              position: position,
              onTap: (_) {},
              items: const [
                SeaNavItem(icon: CrewIcons.shipWheel, label: 'Feed'),
                SeaNavItem(icon: CrewIcons.logPose, label: 'Explore'),
              ],
            ),
          ),
        ),
      ),
    );
    final wave = find.byKey(const ValueKey('tab-indicator'));
    expect(wave, findsOneWidget);
    double centerX() => t.getCenter(wave).dx;
    final atFeed = centerX();
    position.value = 0.5;
    await t.pump();
    final halfway = centerX();
    position.value = 1;
    await t.pump();
    final atExplore = centerX();
    expect(atExplore - atFeed, moreOrLessEquals(200, epsilon: 1), reason: 'one tab = 400 / 2');
    expect(halfway - atFeed, moreOrLessEquals(100, epsilon: 1));
  });

  test('the sea continues from one tab into the next', () {
    const width = 393.0; // odd on purpose
    for (final (wavelength, phase) in [(140.0, 0.1), (180.0, -0.4), (220.0, 0.9)]) {
      double surface(int page, double x) => WavePainter(
        color: Colors.white,
        phase: phase,
        wavelength: wavelength,
        page: page,
      ).surfaceAt(x, const Size(width, 46), 0.37);
      for (var page = 0; page < 3; page++) {
        expect(surface(page, width), moreOrLessEquals(surface(page + 1, 0), epsilon: 1e-6));
      }
    }
  });

  testWidgets('both tabs keep their waves rolling while you swipe between them', (t) async {
    await t.pumpWidget(
      wrap(
        TabStack(index: 0, onChanged: (_) {}, children: const [AnimatedSea(), AnimatedSea(), AnimatedSea()]),
      ),
    );
    List<bool> ticking() => [
      for (final e in find.byType(AnimatedSea).evaluate()) TickerMode.valuesOf(e).enabled,
    ];
    List<int> pages() => [
      for (final p in t.widgetList<CustomPaint>(
        find.descendant(of: find.byType(AnimatedSea), matching: find.byType(CustomPaint)),
      ))
        (p.painter! as WavePainter).page,
    ];
    final finger = await t.startGesture(const Offset(600, 300));
    await finger.moveBy(const Offset(-50, 0));
    await finger.moveBy(const Offset(-250, 0));
    await t.pump();
    expect(ticking(), [true, true]);
    expect(pages().toSet(), {0, 1}, reason: 'each tab shows its own stretch of the sea');
    await finger.up();
    await t.pump(const Duration(seconds: 1));
  });

  test('the orange wave ripples between tabs and rests in the same shape on each', () {
    double at(double page, double x) => TabWavePainter(page).offsetAt(x, 28);
    double tallest(double page) =>
        [for (var x = 0.0; x <= 28; x += 0.5) at(page, x).abs()].reduce((a, b) => a > b ? a : b);
    for (var x = 0.0; x <= 28; x += 4) {
      expect(at(0, x), moreOrLessEquals(at(1, x), epsilon: 1e-6));
      expect(at(0, x), moreOrLessEquals(at(3, x), epsilon: 1e-6));
    }
    expect(at(0.1, 7), isNot(moreOrLessEquals(at(0, 7), epsilon: 0.1)), reason: 'crests travel');
    expect(tallest(0.5), greaterThan(tallest(0) * 1.5), reason: 'bigger swell mid-way');
  });
}
