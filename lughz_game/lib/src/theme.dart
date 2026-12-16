import 'package:flutter/material.dart';

class LughzTheme {
  static const ink = Color(0xFF101923);
  static const panel = Color(0xFF182633);
  static const panel2 = Color(0xFF203342);
  static const mint = Color(0xFF69D6B1);
  static const gold = Color(0xFFFFC66D);
  static const coral = Color(0xFFFF8E80);
  static const muted = Color(0xFF9EB1BC);

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: mint,
      brightness: Brightness.dark,
      primary: mint,
      secondary: gold,
      surface: panel,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: ink,
      fontFamily: 'Arial',
      appBarTheme: const AppBarTheme(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: mint,
          foregroundColor: ink,
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}
