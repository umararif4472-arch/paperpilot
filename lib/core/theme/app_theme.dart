import 'package:flutter/material.dart';

/// PaperPilot brand — Editorial Paper, Obsidian & Gold.
/// Premium, minimal, elegant. Gold is used strategically: primary
/// actions, selected states and premium elements only.
class AppTheme {
  // Brand palette (exact, from the brand brief)
  static const Color gold = Color(0xFFD6A94F);
  static const Color goldDark = Color(0xFFB8912F);
  static const Color obsidian = Color(0xFF17191F);
  static const Color champagne = Color(0xFFF0D89A);
  static const Color ivory = Color(0xFFF5F4F0);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color mutedText = Color(0xFF85847F);

  // Dark-mode palette (defined for the future dark theme)
  static const Color darkBackground = Color(0xFF111318);
  static const Color darkSurface = Color(0xFF1D2027);

  // Semantic aliases used across the app
  static const Color primary = gold;
  static const Color primaryDark = goldDark;
  static const Color background = ivory;
  static const Color dark = obsidian;
  static const Color secondaryText = mutedText;
  static const Color chipBackground = Color(0xFFF3EAD3);
  static const Color border = Color(0xFFE7E3D9);
  static const Color accent = gold;
  static const Color teal = Color(0xFF5F7263); // muted sage, editorial

  /// The one place a gradient survives the brand rules: the scan hero
  /// uses a deep obsidian surface, not a colour gradient.
  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF22252D), obsidian],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient scanGradient = heroGradient;

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: gold,
        primary: gold,
        onPrimary: obsidian,
        surface: pureWhite,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: obsidian,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: pureWhite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: border),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: pureWhite,
        indicatorColor: chipBackground,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? goldDark : mutedText);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? obsidian : mutedText,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gold,
          foregroundColor: obsidian,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: obsidian,
        foregroundColor: champagne,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: pureWhite,
        selectedColor: obsidian,
        side: const BorderSide(color: border),
        labelStyle: const TextStyle(color: obsidian, fontSize: 12),
        secondaryLabelStyle: const TextStyle(color: champagne, fontSize: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: pureWhite,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: gold, width: 1.6),
        ),
      ),
    );
  }
}
