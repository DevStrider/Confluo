import 'package:flutter/animation.dart';

/// One place for animation timing, so everything in the app moves alike.
class Motion {
  Motion._();

  /// Small things: an icon growing, a colour changing.
  static const quick = Duration(milliseconds: 200);

  /// Bigger things: a screen or a card appearing.
  static const medium = Duration(milliseconds: 300);

  /// Something arriving: fast start, soft landing.
  static const Curve enter = Curves.easeOutCubic;

  /// Something leaving: soft start, quick finish.
  static const Curve exit = Curves.easeInCubic;

  /// Something changing in place.
  static const Curve move = Curves.easeInOutCubic;
}
