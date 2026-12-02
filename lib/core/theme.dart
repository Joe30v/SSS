import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One set of SSS colours. There are two: [dark] and [light], matching the
/// "sss-dark" / "sss-light" tokens in the design prototype.
class SssPalette {
  const SssPalette({
    required this.brightness,
    required this.bg,
    required this.nav,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.onAccent,
    required this.accentSurface,
    required this.accentBorder,
    required this.accentPill,
    required this.accentText,
    required this.accepted,
    required this.acceptedSurface,
    required this.declined,
    required this.dangerText,
    required this.dangerBorder,
    required this.waiting,
    required this.waitingSurface,
  });

  final Brightness brightness;
  final Color bg, nav, surface1, surface2, surface3, border, borderStrong;
  final Color text, textSecondary, textMuted;
  final Color accent, onAccent, accentSurface, accentBorder, accentPill, accentText;
  final Color accepted, acceptedSurface, declined, dangerText, dangerBorder, waiting, waitingSurface;

  static const dark = SssPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF111316),
    nav: Color(0xFF15171A),
    surface1: Color(0xFF1A1D21),
    surface2: Color(0xFF22262B),
    surface3: Color(0xFF2A2F36),
    border: Color(0xFF30353C),
    borderStrong: Color(0xFF474E58),
    text: Color(0xFFF4F6F8),
    textSecondary: Color(0xFFD6DBE1),
    textMuted: Color(0xFFB3BBC6),
    accent: Color(0xFF8AB4F8),
    onAccent: Color(0xFF0A1A33),
    accentSurface: Color(0xFF18263A),
    accentBorder: Color(0xFF2C4670),
    accentPill: Color(0xFF22385A),
    accentText: Color(0xFFAECBFA),
    accepted: Color(0xFF6CD38A),
    acceptedSurface: Color(0xFF16301F),
    declined: Color(0xFFF28B82),
    dangerText: Color(0xFFF6A8A1),
    dangerBorder: Color(0xFF5A2A27),
    waiting: Color(0xFFF3C35A),
    waitingSurface: Color(0xFF2D2513),
  );

  static const light = SssPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF5F6F8),
    nav: Color(0xFFF2F4F7),
    surface1: Color(0xFFFFFFFF),
    surface2: Color(0xFFEEF1F5),
    surface3: Color(0xFFE6EAF0),
    border: Color(0xFFDCE1E8),
    borderStrong: Color(0xFFC2C9D2),
    text: Color(0xFF101418),
    textSecondary: Color(0xFF2C333D),
    textMuted: Color(0xFF4A5361),
    accent: Color(0xFF0A50C2),
    onAccent: Color(0xFFFFFFFF),
    accentSurface: Color(0xFFEAF1FE),
    accentBorder: Color(0xFFB7CEF7),
    accentPill: Color(0xFFD6E4FC),
    accentText: Color(0xFF0A47A8),
    accepted: Color(0xFF11652A),
    acceptedSurface: Color(0xFFE5F4E9),
    declined: Color(0xFFA8211A),
    dangerText: Color(0xFFA8211A),
    dangerBorder: Color(0xFFF3C3BE),
    waiting: Color(0xFF7A4F00),
    waitingSurface: Color(0xFFFEF4DA),
  );

  static SssPalette of(Brightness b) => b == Brightness.light ? light : dark;
}

/// The colours in use right now (light by day, dark by night: see
/// appearance.dart). The app redraws every screen when this changes.
abstract final class SssColors {
  static SssPalette _p = SssPalette.dark;
  static SssPalette get palette => _p;
  static void use(SssPalette p) => _p = p;

  static Color get bg => _p.bg;
  static Color get nav => _p.nav;
  static Color get surface1 => _p.surface1;
  static Color get surface2 => _p.surface2;
  static Color get surface3 => _p.surface3;
  static Color get border => _p.border;
  static Color get borderStrong => _p.borderStrong;
  static Color get text => _p.text;
  static Color get textSecondary => _p.textSecondary;
  static Color get textMuted => _p.textMuted;
  static Color get accent => _p.accent;
  static Color get onAccent => _p.onAccent;
  static Color get accentSurface => _p.accentSurface;
  static Color get accentBorder => _p.accentBorder;
  static Color get accentPill => _p.accentPill;
  static Color get accentText => _p.accentText;
  static Color get accepted => _p.accepted;
  static Color get acceptedSurface => _p.acceptedSurface;
  static Color get declined => _p.declined;
  static Color get dangerText => _p.dangerText;
  static Color get dangerBorder => _p.dangerBorder;
  static Color get waiting => _p.waiting;
  static Color get waitingSurface => _p.waitingSurface;
}

/// Easy to read for every age and eyesight (bundled in assets/fonts).
const kSssFont = 'Atkinson Hyperlegible';

ThemeData buildSssTheme(SssPalette c) {
  final light = c.brightness == Brightness.light;
  final scheme = ColorScheme.fromSeed(seedColor: c.accent, brightness: c.brightness).copyWith(
    primary: c.accent,
    onPrimary: c.onAccent,
    secondaryContainer: c.accentPill,
    onSecondaryContainer: c.accentText,
    surface: c.surface1,
    onSurface: c.text,
    onSurfaceVariant: c.textMuted,
    outline: c.borderStrong,
    outlineVariant: c.border,
    error: c.declined,
  );
  // Dark status-bar icons on the light look, light icons on the dark one.
  final statusBar = light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light;
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: c.brightness, fontFamily: kSssFont);
  return base.copyWith(
    scaffoldBackgroundColor: c.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: statusBar,
    ),
    cardTheme: CardThemeData(
      color: c.surface1,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.border),
      ),
    ),
    dividerColor: c.border,
    navigationBarTheme: NavigationBarThemeData(backgroundColor: c.nav, indicatorColor: c.accentPill),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface1, modalBackgroundColor: c.surface1),
    dialogTheme: DialogThemeData(backgroundColor: c.surface1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: light ? const Color(0xFF1D2127) : c.text,
      contentTextStyle: TextStyle(fontFamily: kSssFont, color: light ? Colors.white : c.bg),
      actionTextColor: light ? const Color(0xFF8AB4F8) : const Color(0xFF0A50C2),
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
        foregroundColor: c.text,
        side: BorderSide(color: c.borderStrong),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface1,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
    ),
  );
}
