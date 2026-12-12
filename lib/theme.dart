import 'package:material_ui/material_ui.dart';

/// Chit's look: deep teal with a warm coral accent, soft rounded cards.
class ChitColors {
  static const teal = Color(0xFF0F766E);
  static const tealDeep = Color(0xFF0B4F4A);
  static const coral = Color(0xFFFF7A59);
  static const sun = Color(0xFFFFC857);
  static const mint = Color(0xFFDDF3EE);
}

ThemeData chitTheme(Brightness b, {List<String>? fontFallback}) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: ChitColors.teal,
    brightness: b,
    primary: dark ? const Color(0xFF5ED3C2) : ChitColors.teal,
    secondary: ChitColors.coral,
    tertiary: dark ? const Color(0xFFFFB38A) : const Color(0xFFB4532A),
    surface: dark ? const Color(0xFF0F1716) : const Color(0xFFF6F8F7),
  );
  final radius = BorderRadius.circular(18);
  // Text styles from the platform's typography, so custom ones keep its font.
  final text = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamilyFallback: fontFallback).textTheme;
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamilyFallback: fontFallback,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: text.titleLarge!.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: dark ? const Color(0xFF172322) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: dark ? const Color(0xFF253533) : const Color(0xFFE3EBE9)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1A2826) : const Color(0xFFF0F5F4),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: text.labelLarge!.copyWith(fontWeight: FontWeight.w600, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: ChitColors.coral,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF121C1B) : Colors.white,
      indicatorColor: scheme.primary.withValues(alpha: 0.14),
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
  );
}
