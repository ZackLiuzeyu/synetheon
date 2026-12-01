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

/// The app's typeface: Songti by default, switchable in Settings (黑体, 楷体, 仿宋…). Titles use the
/// same family, set larger and letter-spaced.
class AppFont {
  const AppFont(this.id, this.label, this.family, this.fallback);
  final String id, label;
  final String family;
  final List<String> fallback;
}

class AppFonts {
  AppFonts._();
  static const _serif = ['STSong', 'Source Han Serif SC', 'Noto Serif CJK SC', 'Noto Serif SC', 'SimSun', 'Georgia', 'serif'];
  static const _sans = ['Heiti SC', 'Hiragino Sans GB', 'Microsoft YaHei', 'Noto Sans CJK SC', 'sans-serif'];
  static const choices = [
    AppFont('songti', 'Songti (宋体)', 'Songti SC', _serif),
    AppFont('heiti', 'Heiti (黑体)', 'PingFang SC', _sans),
    AppFont('kaiti', 'Kaiti (楷体)', 'Kaiti SC', ['STKaiti', 'KaiTi', ..._serif]),
    AppFont('fangsong', 'Fangsong (仿宋)', 'STFangsong', ['FangSong', ..._serif]),
    AppFont('yuanti', 'Yuanti (圆体)', 'Yuanti SC', _sans),
    AppFont('lanting', 'Lantinghei (兰亭黑)', 'Lantinghei SC', _sans),
    AppFont('libian', 'Libian (隶变)', 'Libian SC', _serif),
    AppFont('weibei', 'Weibei (魏碑)', 'Weibei SC', _serif),
    AppFont('xingkai', 'Xingkai (行楷)', 'Xingkai SC', _serif),
    AppFont('hannotate', 'Hannotate (手札)', 'Hannotate SC', _sans),
  ];
  static AppFont current = choices.first;
  static void use(String? id) => current = choices.firstWhere((f) => f.id == id, orElse: () => choices.first);

  static String get serif => current.family;
  static List<String> get serifFallback => current.fallback;
  static TextStyle get title => TextStyle(fontFamily: current.family, fontFamilyFallback: current.fallback, fontWeight: FontWeight.w600, letterSpacing: 0.6);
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

/// The house buttons: no Material ripple. Filled buttons brighten on hover and darken and sink a
/// little on press; outlined and text buttons take a soft gold wash. Squared, letter-spaced.
class AppButtons {
  AppButtons._();

  static const _labelBold = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.8);
  static const _padding = EdgeInsets.symmetric(horizontal: 22, vertical: 13);
  static final _shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill));
  static const _gold = AppColors.gold;

  static Color _on(Color seed) => seed.computeLuminance() > 0.4 ? AppColors.ink : AppColors.ivory;

  static WidgetStateProperty<Color?> _fill(Color seed) => WidgetStateProperty.resolveWith((s) {
    if (s.contains(WidgetState.disabled)) return seed.withValues(alpha: 0.35);
    if (s.contains(WidgetState.pressed)) return Color.lerp(seed, Colors.black, 0.18);
    if (s.contains(WidgetState.hovered)) return Color.lerp(seed, Colors.white, 0.10);
    return seed;
  });

  static WidgetStateProperty<Color?> _wash(Color tint) => WidgetStateProperty.resolveWith((s) {
    if (s.contains(WidgetState.pressed)) return tint.withValues(alpha: 0.18);
    if (s.contains(WidgetState.hovered) || s.contains(WidgetState.focused)) return tint.withValues(alpha: 0.09);
    return Colors.transparent;
  });

  static ButtonStyle _base() => const ButtonStyle(
    splashFactory: NoSplash.splashFactory,
    animationDuration: Duration(milliseconds: 160),
    enableFeedback: false,
    mouseCursor: WidgetStatePropertyAll(SystemMouseCursors.click),
  );

  static ButtonStyle filled(Color seed) => _base().merge(
    FilledButton.styleFrom(foregroundColor: _on(seed), elevation: 0, shape: _shape, padding: _padding, textStyle: _labelBold),
  ).copyWith(
    backgroundColor: _fill(seed),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.hovered) && !s.contains(WidgetState.pressed) ? 2 : 0),
    shadowColor: WidgetStatePropertyAll(seed.withValues(alpha: 0.35)),
  );

  static ButtonStyle elevated(Color seed) => filled(seed);

  static ButtonStyle outlined(Color seed) => _base().merge(
    OutlinedButton.styleFrom(foregroundColor: seed, shape: _shape, padding: _padding, textStyle: _labelBold),
  ).copyWith(
    overlayColor: _wash(_gold),
    side: WidgetStateProperty.resolveWith(
      (s) => BorderSide(color: s.contains(WidgetState.hovered) ? _gold : seed.withValues(alpha: 0.6), width: 1),
    ),
  );

  static ButtonStyle text(Color seed) => _base().merge(
    TextButton.styleFrom(
      foregroundColor: seed,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.textButton)),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.6),
    ),
  ).copyWith(overlayColor: _wash(_gold));

  static Color onSend(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? AppColors.ink : AppColors.ivory;

  /// The chat's send button: brand fill, contrasting arrow, a soft disabled look that still reads
  static ButtonStyle sendButton(BuildContext c) {
    final dark = Theme.of(c).brightness == Brightness.dark;
    final fill = AppColors.primaryByDark(dark);
    final on = onSend(c);
    return IconButton.styleFrom(
      minimumSize: const Size(44, 44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
      splashFactory: NoSplash.splashFactory,
    ).copyWith(
      backgroundColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return fill.withValues(alpha: 0.35);
        if (s.contains(WidgetState.pressed)) return Color.lerp(fill, Colors.black, 0.18);
        if (s.contains(WidgetState.hovered)) return Color.lerp(fill, Colors.white, 0.12);
        return fill;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? on.withValues(alpha: 0.7) : on),
      iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? on.withValues(alpha: 0.7) : on),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
    );
  }

  /// Cinnabar for destructive confirmations
  static ButtonStyle filledDanger() => filled(AppColors.danger);

  /// An outlined pill in another colour (red "Discard", status colours); the border follows the colour
  static ButtonStyle? outlinedColored(Color? c) =>
      c == null
      ? null
      : _base().merge(OutlinedButton.styleFrom(foregroundColor: c, side: BorderSide(color: c.withValues(alpha: 0.75), width: 1))).copyWith(overlayColor: _wash(c));
}
