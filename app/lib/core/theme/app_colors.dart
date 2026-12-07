import 'package:material_ui/material_ui.dart';

/// Confluo palette: white decks, Grand-Line sea blues, and a few accents
/// borrowed from a straw hat (yellow + red band) and a ninja's jumpsuit
/// (orange). Blues are ocean blues, deliberately brighter and greener than
/// the classic "social network" blue.
class AppColors {
  AppColors._();

  // Sea
  static const Color sea = Color(0xFF1E9BD7); // primary: open sea
  static const Color deepSea = Color(0xFF0B5FA5); // pressed / headers
  static const Color abyss = Color(0xFF083B6B); // text on light surfaces
  static const Color shallows = Color(0xFF7FD3F5); // highlights
  static const Color foam = Color(0xFFEAF7FD); // tinted surfaces
  static const Color mist = Color(0xFFF5FBFE); // scaffold background

  // Accents
  static const Color strawHat = Color(0xFFF4C430);
  static const Color hatBand = Color(0xFFD7263D);
  static const Color ninjaOrange = Color(0xFFF7941D);

  // Neutrals
  static const Color white = Color(0xFFFFFFFF);
  static const Color ink = Color(0xFF14273A);
  static const Color slate = Color(0xFF5B7083);
  static const Color divider = Color(0xFFDCEBF3);

  static const LinearGradient seaGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [shallows, sea, deepSea],
  );
}
