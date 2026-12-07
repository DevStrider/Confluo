import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/motion.dart';

/// Fades its child in while sliding it up a little, once, when built
/// (after [delay]). Shows the child at once when [animate] is false or the system asks for
/// reduced motion.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.animate = true,
    this.offset = const Offset(0, 0.04),
  });

  final Widget child;
  final Duration delay;

  /// Read once, when the widget first appears.
  final bool animate;

  /// Start position as a fraction of the child's size.
  final Offset offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.medium);
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Motion.enter);
  Timer? _delay;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!widget.animate || reduceMotion) {
      _c.value = 1;
    } else {
      _start();
    }
  }

  void _start() {
    _delay?.cancel();
    if (widget.delay == Duration.zero) {
      _c.forward(from: 0);
    } else {
      _delay = Timer(widget.delay, () {
        if (mounted) _c.forward(from: 0);
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder:
          (context, child) => Opacity(
            opacity: _t.value,
            child: FractionalTranslation(translation: widget.offset * (1 - _t.value), child: child),
          ),
    );
  }
}

/// Remembers which posts already played their entrance, so scrolling back
/// up doesn't replay it. A new feed load or filter (a new [generation])
/// starts over.
class EntranceMemory {
  String? _generation;
  final _seen = <String>{};

  bool firstTime(String generation, String key) {
    if (generation != _generation) {
      _generation = generation;
      _seen.clear();
    }
    return _seen.add(key);
  }
}
