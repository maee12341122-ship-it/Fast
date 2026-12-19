import 'package:flutter/material.dart';

/// LUGHZ visual identity: vivid arcade colors over a comfortable midnight canvas.
class LughzTheme {
  static const ink = Color(0xFF111329);
  static const panel = Color(0xFF1C2040);
  static const panel2 = Color(0xFF292E58);
  static const mint = Color(0xFF20D6C2); // electric turquoise
  static const gold = Color(0xFFFFC857); // warm reward gold
  static const coral = Color(0xFFFF6685); // energetic coral
  static const violet = Color(0xFF8B6CFF);
  static const blue = Color(0xFF55A7FF);
  static const lime = Color(0xFFB8EF62);
  static const muted = Color(0xFFB5B9D2);

  static const List<Color> worldColors = [
    violet,
    mint,
    coral,
    gold,
    blue,
    lime,
    Color(0xFFFF8A4C),
    Color(0xFFE879F9),
  ];

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: violet,
      brightness: Brightness.dark,
      primary: mint,
      secondary: gold,
      tertiary: coral,
      surface: panel,
      error: const Color(0xFFFF647C),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: ink,
      fontFamily: 'Arial',
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0x22FFFFFF)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: panel,
        indicatorColor: violet.withValues(alpha: .28),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              color: states.contains(WidgetState.selected) ? mint : muted,
              fontWeight: FontWeight.w800,
              fontSize: 11,
            )),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: violet,
          foregroundColor: Colors.white,
          disabledBackgroundColor: panel2,
          shadowColor: violet.withOpacity(.24),
          elevation: 2,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: Colors.white.withOpacity(.08)),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, letterSpacing: .1),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: mint,
          side: BorderSide(color: mint.withOpacity(.7), width: 1.2),
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: panel2,
        selectedColor: violet.withValues(alpha: .28),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        labelStyle:
            const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panel,
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: Colors.white.withOpacity(.10)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: BorderSide(color: Colors.white.withOpacity(.10)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: mint, width: 1.5),
        ),
        hintStyle: const TextStyle(color: muted, fontSize: 12),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: mint,
        linearTrackColor: Color(0x3320D6C2),
      ),
    );
  }
}
