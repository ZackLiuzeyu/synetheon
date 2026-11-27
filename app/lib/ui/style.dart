import 'package:flutter/material.dart';

/// Colours, radii and button styles taken from pncs_app
/// (lib/theme/app_colors.dart, lib/theme/app_radius.dart, the ThemeData in lib/main.dart).
class AppColors {
  AppColors._();

  /// Morandi mist blue (light) and glacier blue (dark): pncs_app's brand colours
  static const Color primaryLight = Color(0xFF4C758F);
  static const Color primaryDark = Color(0xFF6B92AB);

  /// Destructive actions (pncs_app's dialog actions use this red)
  static const Color danger = Color(0xFFEF4444);

  static Color primaryByDark(bool isDark) => isDark ? primaryDark : primaryLight;
  static Color primary(BuildContext context) => primaryByDark(Theme.of(context).brightness == Brightness.dark);

  static Color cardBackgroundByColor(Color primary, bool isDark) =>
      isDark ? (Color.lerp(const Color(0xFF141720), primary, 0.14) ?? const Color(0xFF181B24)) : Colors.white;

  static Color subtleBackgroundByColor(Color primary, bool isDark) => isDark
      ? (Color.lerp(const Color(0xFF1C1F28), primary, 0.15) ?? const Color(0xFF222632))
      : (Color.lerp(const Color(0xFFF3F5F8), primary, 0.10) ?? const Color(0xFFEEF2F6));

  static Color borderColorByColor(Color primary, bool isDark) => isDark
      ? (Color.lerp(const Color(0xFF282C38), primary, 0.20) ?? const Color(0xFF303542))
      : (Color.lerp(const Color(0xFFE2E8F0), primary, 0.16) ?? const Color(0xFFE0E6EE));

  static bool _dark(BuildContext c, bool? isDark) => isDark ?? Theme.of(c).brightness == Brightness.dark;
  static Color cardBackground(BuildContext c, {bool? isDark}) =>
      cardBackgroundByColor(primaryByDark(_dark(c, isDark)), _dark(c, isDark));
  static Color subtleBackground(BuildContext c, {bool? isDark}) =>
      subtleBackgroundByColor(primaryByDark(_dark(c, isDark)), _dark(c, isDark));
  static Color borderColor(BuildContext c, {bool? isDark}) =>
      borderColorByColor(primaryByDark(_dark(c, isDark)), _dark(c, isDark));
}

class AppRadius {
  AppRadius._();
  static const double card = 16.0;
  static const double dialog = 16.0;
  static const double dropdown = 16.0;
  static const double button = 10.0;
  static const double input = 10.0;
  static const double chip = 10.0;
  static const double badge = 6.0;

  /// Filled / outlined buttons are pills (pncs_app ThemeData: 24), text buttons 20
  static const double pill = 24.0;
  static const double textButton = 20.0;
}

/// pncs_app's button look: brand-filled pills with white bold text, brand-outlined pills, brand text buttons.
class AppButtons {
  AppButtons._();

  static const _labelBold = TextStyle(fontSize: 16, fontWeight: FontWeight.bold);
  static const _padding = EdgeInsets.symmetric(horizontal: 24, vertical: 14);
  static final _pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill));

  static ButtonStyle filled(Color seed) => FilledButton.styleFrom(
    backgroundColor: seed,
    foregroundColor: Colors.white,
    elevation: 0,
    shadowColor: seed.withValues(alpha: 0.3),
    shape: _pill,
    padding: _padding,
    textStyle: _labelBold,
  );

  static ButtonStyle elevated(Color seed) => ElevatedButton.styleFrom(
    backgroundColor: seed,
    foregroundColor: Colors.white,
    elevation: 0,
    shadowColor: seed.withValues(alpha: 0.3),
    shape: _pill,
    padding: _padding,
    textStyle: _labelBold,
  );

  static ButtonStyle outlined(Color seed) => OutlinedButton.styleFrom(
    foregroundColor: seed,
    shape: _pill,
    side: BorderSide(color: seed, width: 1.4),
    padding: _padding,
    textStyle: _labelBold,
  );

  static ButtonStyle text(Color seed) => TextButton.styleFrom(
    foregroundColor: seed,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.textButton)),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
  );

  /// A red filled pill for destructive confirmations
  static ButtonStyle filledDanger() => filled(AppColors.danger);

  /// An outlined pill in another colour (red "Discard", status colours); the border follows the colour
  static ButtonStyle? outlinedColored(Color? c) =>
      c == null ? null : OutlinedButton.styleFrom(foregroundColor: c, side: BorderSide(color: c, width: 1.4));
}
