import 'package:flutter/material.dart';

/// Colours, radii and button styles taken from pncs_app
/// (lib/theme/app_colors.dart, lib/theme/app_radius.dart, the ThemeData in lib/main.dart).
class AppColors {
  AppColors._();

  /// Synetheon · 智谕 — a classical palette: ink-blue (藏青) on rice paper (宣纸), antique gold (古金)
  /// accents and hairlines. Dark mode: gold and ivory on ink (墨).
  static const Color primaryLight = Color(0xFF1F3A5F); // 藏青
  static const Color primaryDark = Color(0xFFC9A96E); // 古金 on ink
  static const Color gold = Color(0xFFA8864A); // 古金
  static const Color goldLight = Color(0xFFC9A96E);
  static const Color ink = Color(0xFF1C2230); // 墨
  static const Color paper = Color(0xFFF6F1E7); // 宣纸
  static const Color ivory = Color(0xFFFFFDF8); // 象牙

  /// Destructive actions: cinnabar (朱砂)
  static const Color danger = Color(0xFFB23A2E);

  static Color primaryByDark(bool isDark) => isDark ? primaryDark : primaryLight;
  static Color primary(BuildContext context) => primaryByDark(Theme.of(context).brightness == Brightness.dark);
  static Color accent(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? goldLight : gold;

  static Color cardBackgroundByColor(Color primary, bool isDark) => isDark ? const Color(0xFF181B23) : ivory;

  static Color subtleBackgroundByColor(Color primary, bool isDark) => isDark ? const Color(0xFF20232C) : const Color(0xFFEFE8DA);

  static Color borderColorByColor(Color primary, bool isDark) => isDark ? const Color(0xFF3A3528) : const Color(0xFFE2D6BE);

  static bool _dark(BuildContext c, bool? isDark) => isDark ?? Theme.of(c).brightness == Brightness.dark;
  static Color cardBackground(BuildContext c, {bool? isDark}) =>
      cardBackgroundByColor(primaryByDark(_dark(c, isDark)), _dark(c, isDark));
  static Color subtleBackground(BuildContext c, {bool? isDark}) =>
      subtleBackgroundByColor(primaryByDark(_dark(c, isDark)), _dark(c, isDark));
  static Color borderColor(BuildContext c, {bool? isDark}) =>
      borderColorByColor(primaryByDark(_dark(c, isDark)), _dark(c, isDark));
}

/// Serif for titles and the name (宋体 / 思源宋体), the UI sans for everything else.
class AppFonts {
  AppFonts._();
  static const String serif = 'Songti SC';
  static const List<String> serifFallback = ['STSong', 'Source Han Serif SC', 'Noto Serif CJK SC', 'Noto Serif SC', 'SimSun', 'Georgia', 'serif'];
  static const TextStyle title = TextStyle(fontFamily: serif, fontFamilyFallback: serifFallback, fontWeight: FontWeight.w600, letterSpacing: 0.6);
}

class AppRadius {
  AppRadius._();
  static const double card = 10.0;
  static const double dialog = 12.0;
  static const double dropdown = 10.0;
  static const double button = 6.0;
  static const double input = 6.0;
  static const double chip = 6.0;
  static const double badge = 4.0;

  /// Buttons are gently squared (a classical tablet, not a pill)
  static const double pill = 6.0;
  static const double textButton = 6.0;
}

/// pncs_app's button look: brand-filled pills with white bold text, brand-outlined pills, brand text buttons.
class AppButtons {
  AppButtons._();

  static const _labelBold = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.8);
  static const _padding = EdgeInsets.symmetric(horizontal: 22, vertical: 13);
  static final _pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill));

  static Color _on(Color seed) => seed.computeLuminance() > 0.4 ? AppColors.ink : AppColors.ivory;

  static ButtonStyle filled(Color seed) => FilledButton.styleFrom(
    backgroundColor: seed,
    foregroundColor: _on(seed),
    elevation: 0,
    shadowColor: seed.withValues(alpha: 0.3),
    shape: _pill,
    padding: _padding,
    textStyle: _labelBold,
  );

  static ButtonStyle elevated(Color seed) => ElevatedButton.styleFrom(
    backgroundColor: seed,
    foregroundColor: _on(seed),
    elevation: 0,
    shadowColor: seed.withValues(alpha: 0.3),
    shape: _pill,
    padding: _padding,
    textStyle: _labelBold,
  );

  static ButtonStyle outlined(Color seed) => OutlinedButton.styleFrom(
    foregroundColor: seed,
    shape: _pill,
    side: BorderSide(color: seed.withValues(alpha: 0.7), width: 1),
    padding: _padding,
    textStyle: _labelBold,
  );

  static ButtonStyle text(Color seed) => TextButton.styleFrom(
    foregroundColor: seed,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.textButton)),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.6),
  );

  /// A red filled pill for destructive confirmations
  static ButtonStyle filledDanger() => filled(AppColors.danger);

  /// An outlined pill in another colour (red "Discard", status colours); the border follows the colour
  static ButtonStyle? outlinedColored(Color? c) =>
      c == null ? null : OutlinedButton.styleFrom(foregroundColor: c, side: BorderSide(color: c, width: 1.4));
}
