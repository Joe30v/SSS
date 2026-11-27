import 'package:flutter/material.dart';

/// Colours match the SSS design tokens in Figma ("SSS Colors" collection).
abstract final class SssColors {
  static const bg = Color(0xFF0F1115);
  static const nav = Color(0xFF12151A);
  static const surface1 = Color(0xFF181B21);
  static const surface2 = Color(0xFF20242C);
  static const surface3 = Color(0xFF2C3240);
  static const border = Color(0xFF2A2F38);
  static const borderStrong = Color(0xFF3A3F4A);
  static const text = Color(0xFFF2F4F7);
  static const textSecondary = Color(0xFFC5CBD6);
  static const textMuted = Color(0xFF9AA3B2);
  static const accent = Color(0xFF8EA2FF);
  static const accentSurface = Color(0xFF1C2030);
  static const accentBorder = Color(0xFF2E3550);
  static const accepted = Color(0xFF5FD3A4);
  static const declined = Color(0xFFFF7A7A);
  static const dangerText = Color(0xFFFF9A9A);
  static const dangerBorder = Color(0xFF4A2A2E);
  static const waiting = Color(0xFFF2C14E);
}

ThemeData buildSssTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: SssColors.accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: SssColors.accent,
    onPrimary: SssColors.bg,
    surface: SssColors.surface1,
    onSurface: SssColors.text,
    error: SssColors.declined,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.dark);
  return base.copyWith(
    scaffoldBackgroundColor: SssColors.bg,
    appBarTheme: const AppBarTheme(backgroundColor: SssColors.bg, elevation: 0, centerTitle: false),
    cardTheme: CardThemeData(
      color: SssColors.surface1,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: SssColors.border),
      ),
    ),
    dividerColor: SssColors.border,
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: SssColors.nav,
      indicatorColor: SssColors.accentSurface,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: SssColors.text,
        side: const BorderSide(color: SssColors.borderStrong),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: SssColors.surface1,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: SssColors.border),
      ),
    ),
  );
}
