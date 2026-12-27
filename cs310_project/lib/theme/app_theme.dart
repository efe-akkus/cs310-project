import 'package:flutter/material.dart';

class Space {
  static const double page = 20, gap = 16, radius = 16;
  // Empty space between two widgets, from small to large.
  static const double small = 8, medium = 12, section = 20, large = 24;
  static const extraLarge = 28.0;
  static const content = EdgeInsets.all(page);
}

class AppColors {
  /// The dark green of SplitMate.
  static const brand = Color(0xff216451);
}

/// Text styles used by more than one screen.
class AppText {
  /// Small notes under a form or a list.
  static const small = TextStyle(fontSize: 12);
  static const bold = TextStyle(fontWeight: FontWeight.bold);

  static TextStyle error(BuildContext context) =>
      TextStyle(color: Theme.of(context).colorScheme.error);

  /// The heading of a section, like "Your people".
  static TextStyle? title(BuildContext context) => Theme.of(
    context,
  ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold);

  static TextStyle? pageHeading(BuildContext context) => Theme.of(
    context,
  ).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.bold);

  static TextStyle? heading(BuildContext context) =>
      Theme.of(context).textTheme.headlineMedium;

  static TextStyle? subtitle(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium;

  /// The largest text on a page, like the greeting or the invite code.
  static TextStyle? bigTitle(BuildContext context) => Theme.of(
    context,
  ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold);
}

class AppTheme {
  static ThemeData build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.brand,
      brightness: brightness,
      primary: dark ? const Color(0xff91d5b7) : AppColors.brand,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'SplitMateRoboto',
      colorScheme: scheme,
      scaffoldBackgroundColor: dark
          ? const Color(0xff121a17)
          : const Color(0xfffafcfb),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        scrolledUnderElevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Space.radius),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .55)),
        ),
      ),
    );
  }
}
