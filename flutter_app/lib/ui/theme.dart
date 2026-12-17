import 'package:flutter/material.dart';

/// Jeton de thème commun (équivalent Dart de Socle.swift) : thème sombre par défaut.
class Socle {
  static const double scale = 1.1;

  // MARK: Couleurs

  /// Couleurs du thème courant (sombre par défaut).
  static SocleColors colors(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light ? Socle.light : Socle.dark;

  static const SocleColors dark = SocleColors(
    bg: Color(0xFF131316),
    bgSunken: Color(0xFF0C0C0E),
    surface: Color(0xFF1C1C1F),
    surfaceRaised: Color(0xFF232327),
    surfaceHover: Color(0xFF2C2C31),
    control: Color(0xFF2C2C31),
    controlHover: Color(0xFF38383E),
    controlPressed: Color(0xFF232327),
    border: Color(0xFF303035),
    borderStrong: Color(0xFF404046),
    borderSubtle: Color(0xFF26262A),
    borderControl: Color(0xFF7A7A82),
    textStrong: Color(0xFFFFFFFF),
    text: Color(0xFFF5F5F7),
    textMuted: Color(0xFF98989F),
    textSubtle: Color(0xFF8A8A92),
    textDisabled: Color(0xFF636368),
    accent: Color(0xFF0A84FF),
    accentText: Color(0xFF409CFF),
    accentFill: Color(0xFF0369A1),
    accentFillHover: Color(0xFF075985),
    accentFillPressed: Color(0xFF0C4A6E),
    onAccentFill: Color(0xFFFFFFFF),
    action: Color(0xFFFBBF24),
    onAction: Color(0xFF1A1A1A),
    success: Color(0xFF30D158),
    danger: Color(0xFFFF453A),
    dangerBg: Color(0xFF4A1C1C),
    dangerBorder: Color(0xFFEF4444),
    focusRing: Color(0xFF409CFF),
    scrim: Color(0xBF000000),
  );

  static const SocleColors light = SocleColors(
    bg: Color(0xFFECE3D0),
    bgSunken: Color(0xFFE6DCC4),
    surface: Color(0xFFF7F1E3),
    surfaceRaised: Color(0xFFF7F1E3),
    surfaceHover: Color(0xFFE6DBC0),
    control: Color(0xFFE1D6BD),
    controlHover: Color(0xFFD8CBAE),
    controlPressed: Color(0xFFCDBF9F),
    border: Color(0xFFD6C9AB),
    borderStrong: Color(0xFFC0B08C),
    borderSubtle: Color(0xFFE3D9C1),
    borderControl: Color(0xFF857859),
    textStrong: Color(0xFF1C180E),
    text: Color(0xFF2B2619),
    textMuted: Color(0xFF5C5340),
    textSubtle: Color(0xFF5F553E),
    textDisabled: Color(0xFFA39B88),
    accent: Color(0xFF0369A1),
    accentText: Color(0xFF035A87),
    accentFill: Color(0xFF0369A1),
    accentFillHover: Color(0xFF075985),
    accentFillPressed: Color(0xFF0C4A6E),
    onAccentFill: Color(0xFFFFFFFF),
    action: Color(0xFFFBBF24),
    onAction: Color(0xFF1A1A1A),
    success: Color(0xFF276038),
    danger: Color(0xFF9E2C1B),
    dangerBg: Color(0xFFF2D9D2),
    dangerBorder: Color(0xFFC0362C),
    focusRing: Color(0xFF035A87),
    scrim: Color(0x732B2619),
  );

  // MARK: Mesures (px)

  static const double space1 = 4;
  static const double space1_5 = 6;
  static const double space2 = 8;
  static const double space2_5 = 10;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;
  static const double space6 = 24;
  static const double space8 = 32;
  static const double radius = 4;
  static const double radiusMd = 6;
  static const double radiusLg = 8;
  static const double radiusXl = 12;
  static const double sizeControl = 32;
  static const double sizeControlLg = 36;
  static const double opacityDisabled = 0.4;

  // MARK: Typographie

  static TextStyle _style(double size, FontWeight weight, {double tracking = 0, bool mono = false}) {
    final pt = (size * scale).roundToDouble();
    return TextStyle(
      fontSize: pt,
      fontWeight: weight,
      letterSpacing: tracking * pt,
      fontFamily: mono ? 'monospace' : null,
    );
  }

  static final TextStyle display = _style(20, FontWeight.bold, tracking: 0.025);
  static final TextStyle heading = _style(16, FontWeight.bold, tracking: 0.025);
  static final TextStyle title = _style(14, FontWeight.bold, tracking: 0.025);
  static final TextStyle bodyLg = _style(14, FontWeight.normal);
  static final TextStyle body = _style(12, FontWeight.normal);
  static final TextStyle label = _style(12, FontWeight.w500);
  static final TextStyle labelStrong = _style(12, FontWeight.bold);
  static final TextStyle eyebrow = _style(12, FontWeight.bold, tracking: 0.05);
  static final TextStyle meta = _style(11, FontWeight.normal);
  static final TextStyle caption = _style(10, FontWeight.normal);
  static final TextStyle buttonLg = _style(14, FontWeight.bold);
  static final TextStyle buttonFlow = _style(12, FontWeight.bold, tracking: 0.025);
  static final TextStyle button = _style(12, FontWeight.w500);
  static final TextStyle monoSm = _style(11, FontWeight.normal, mono: true);

  static ThemeData theme(SocleColors c) {
    return ThemeData(
      brightness: c == light ? Brightness.light : Brightness.dark,
      scaffoldBackgroundColor: c.bg,
      fontFamily: null,
      colorScheme: ColorScheme(
        brightness: c == light ? Brightness.light : Brightness.dark,
        primary: c.accentFill,
        onPrimary: c.onAccentFill,
        secondary: c.accent,
        onSecondary: c.onAccentFill,
        error: c.danger,
        onError: c.textStrong,
        surface: c.surface,
        onSurface: c.text,
      ),
      dividerColor: c.border,
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(radius), border: Border.all(color: c.border)),
        textStyle: meta.copyWith(color: c.text),
      ),
    );
  }
}

class SocleColors {
  const SocleColors({
    required this.bg,
    required this.bgSunken,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceHover,
    required this.control,
    required this.controlHover,
    required this.controlPressed,
    required this.border,
    required this.borderStrong,
    required this.borderSubtle,
    required this.borderControl,
    required this.textStrong,
    required this.text,
    required this.textMuted,
    required this.textSubtle,
    required this.textDisabled,
    required this.accent,
    required this.accentText,
    required this.accentFill,
    required this.accentFillHover,
    required this.accentFillPressed,
    required this.onAccentFill,
    required this.action,
    required this.onAction,
    required this.success,
    required this.danger,
    required this.dangerBg,
    required this.dangerBorder,
    required this.focusRing,
    required this.scrim,
  });

  final Color bg;
  final Color bgSunken;
  final Color surface;
  final Color surfaceRaised;
  final Color surfaceHover;
  final Color control;
  final Color controlHover;
  final Color controlPressed;
  final Color border;
  final Color borderStrong;
  final Color borderSubtle;
  final Color borderControl;
  final Color textStrong;
  final Color text;
  final Color textMuted;
  final Color textSubtle;
  final Color textDisabled;
  final Color accent;
  final Color accentText;
  final Color accentFill;
  final Color accentFillHover;
  final Color accentFillPressed;
  final Color onAccentFill;
  final Color action;
  final Color onAction;
  final Color success;
  final Color danger;
  final Color dangerBg;
  final Color dangerBorder;
  final Color focusRing;
  final Color scrim;
}
