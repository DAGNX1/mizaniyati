import 'package:flutter/material.dart';

class AppColors {
  /// Set by the root widget before every build.
  static bool dark = false;

  static const primary = Color(0xFF0F766E);
  static const primaryLight = Color(0xFF14B8A6);
  static Color get income =>
      dark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);
  static Color get expense =>
      dark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  static Color get background =>
      dark ? const Color(0xFF0E1218) : const Color(0xFFF5F6F8);
  static Color get card => dark ? const Color(0xFF1A2029) : Colors.white;
  static Color get textDark =>
      dark ? const Color(0xFFE8ECF1) : const Color(0xFF1A2332);
  static Color get textMuted =>
      dark ? const Color(0xFF9AA6B6) : const Color(0xFF7A8699);
  static Color get line =>
      dark ? const Color(0xFF2B3340) : const Color(0xFFE3E7ED);
  static Color get track =>
      dark ? const Color(0xFF2B3340) : const Color(0xFFEEF1F4);
  static Color get handle =>
      dark ? const Color(0xFF3A4454) : const Color(0xFFD4DAE2);
}

ThemeData buildTheme() {
  final dark = AppColors.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: AppColors.primary,
    surface: AppColors.card,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: 'Cairo',
    scaffoldBackgroundColor: AppColors.background,
    canvasColor: AppColors.card,
  );
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.textDark,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontFamily: 'Cairo',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.textDark,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: AppColors.line),
      ),
      margin: EdgeInsets.zero,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.card,
      indicatorColor: AppColors.primary.withValues(alpha: 0.12),
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(
            fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: AppColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        textStyle:
            const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
