import 'package:flutter/material.dart';

class AppTheme {
  static const Color primary = Color(0xFF5146E5);
  static const Color primaryDark = Color(0xFF4035C9);
  static const Color primaryLight = Color(0xFF6256ED);
  static const Color background = Color(0xFFF7F8FC);
  static const Color dark = Color(0xFF17182B);
  static const Color secondaryText = Color(0xFF85879A);
  static const Color chipBackground = Color(0xFFEFEDFF);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        surface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: dark,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: chipBackground,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? primary : secondaryText,
          );
        }),
      ),
    );
  }
}
