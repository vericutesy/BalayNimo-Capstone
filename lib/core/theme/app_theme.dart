import 'package:flutter/material.dart';
import 'package:balaynimo/core/widgets/glass.dart';

class AppTheme {
  const AppTheme._();

  static const _blue = Color(0xFF4F6BED);
  static const _navy = Color(0xFF171B4D);

  static ThemeData get light => _build();
  static ThemeData get dark => _build(); // light design lang

  static ThemeData _build() {
    final scheme = ColorScheme.fromSeed(seedColor: _blue).copyWith(
      primary: _blue,
      onPrimary: Colors.white,
      surface: const Color(0xFFF1F3FF),
      onSurface: _navy,
    );
    final glass = Colors.white.withValues(alpha: 0.55);
    final rounded =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c));

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      pageTransitionsTheme: PageTransitionsTheme(builders: {
        for (final p in TargetPlatform.values) p: const _GlassTransition(),
      }),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: _navy,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: glass,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Colors.white, width: 1.2),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(backgroundColor: glass),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: glass,
        border: border(Colors.white),
        enabledBorder: border(Colors.white),
        focusedBorder: border(_blue),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52), shape: rounded),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52), shape: rounded),
      ),
      snackBarTheme:
          const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}

/// Puts the gradient behind every page.
class _GlassTransition extends PageTransitionsBuilder {
  const _GlassTransition();

  @override
  Widget buildTransitions<T>(
          PageRoute<T> route,
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child) =>
      const ZoomPageTransitionsBuilder().buildTransitions(route, context,
          animation, secondaryAnimation, GlassBackground(child: child));
}