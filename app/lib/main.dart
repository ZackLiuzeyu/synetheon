import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/backend.dart';
import 'core/controller.dart';
import 'core/i18n.dart';
import 'ui/shell.dart';
import 'ui/splash.dart';
import 'ui/style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await I18n.load();
  // Shown on the licenses page next to the Flutter packages' own
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Synetheon', 'multiagents'], await rootBundle.loadString('assets/licenses/synetheon-LICENSE.txt'));
    yield LicenseEntryWithLineBreaks(['Bun'], await rootBundle.loadString('assets/licenses/bun-LICENSE.md'));
  });
  // Which typefaces this computer can draw, before the saved choice is applied
  await loadAvailableFonts();
  final prefs = await SharedPreferences.getInstance();
  final app = AppController(prefs);
  runApp(MultiagentsApp(app: app));
  app.connect();
  // Not awaited: the first run asks macOS for notification permission, which must not hold up the window
  unawaited(app.notifier.init());
}

Future<void> loadAvailableFonts() async {
  if (kIsWeb) {
    AppFonts.platform = 'web';
    return;
  }
  AppFonts.platform = switch (defaultTargetPlatform) {
    TargetPlatform.windows => 'win',
    TargetPlatform.linux => 'linux',
    _ => 'mac',
  };
  try {
    final list = await const MethodChannel('synetheon/fonts').invokeListMethod<String>('families');
    if (list != null && list.isNotEmpty) AppFonts.available = list.toSet();
  } catch (_) {
    // No channel (Windows, Linux, tests): every face for this platform is offered
  }
}

ThemeData appTheme(Brightness b) {
  final dark = b == Brightness.dark;
  // Synetheon · 智谕: ink-blue on rice paper with antique-gold accents; gold and ivory on ink at night
  final seed = AppColors.primaryByDark(dark);
  final gold = dark ? AppColors.goldLight : AppColors.gold;
  final text = dark ? const Color(0xFFECE5D6) : AppColors.ink;
  final card = AppColors.cardBackgroundByColor(seed, dark);
  final page = dark ? const Color(0xFF111319) : AppColors.paper;
  final scheme =
      ColorScheme.fromSeed(seedColor: seed, primary: seed, brightness: b, surface: card).copyWith(
        onPrimary: dark ? AppColors.ink : AppColors.ivory,
        secondary: gold,
        onSecondary: AppColors.ink,
        tertiary: gold,
        onSurface: text,
        surfaceContainerLowest: page,
        surfaceContainerLow: card,
        surfaceContainer: AppColors.subtleBackgroundByColor(seed, dark),
        surfaceContainerHigh: AppColors.subtleBackgroundByColor(seed, dark),
        surfaceContainerHighest: AppColors.subtleBackgroundByColor(seed, dark),
        outline: AppColors.borderColorByColor(seed, dark),
        outlineVariant: AppColors.borderColorByColor(seed, dark),
        error: AppColors.danger,
      );
  final border = AppColors.borderColorByColor(seed, dark);
  final hint = dark ? const Color(0xFF9C9383) : const Color(0xFF7A715F);
  final serif = AppFonts.title.copyWith(color: text);
  final base = ThemeData(brightness: b, useMaterial3: true).textTheme;
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    dividerColor: border,
    dividerTheme: DividerThemeData(color: border, thickness: 0.8, space: 1),
    hintColor: hint,
    scaffoldBackgroundColor: card,
    canvasColor: card,
    // Serif throughout (宋体); code and the terminal keep their monospace
    fontFamily: AppFonts.serif,
    fontFamilyFallback: AppFonts.serifFallback,
    textTheme: base
        .copyWith(
          displaySmall: serif.copyWith(fontSize: 30),
          headlineMedium: serif.copyWith(fontSize: 26),
          headlineSmall: serif.copyWith(fontSize: 22),
          titleLarge: serif.copyWith(fontSize: 19),
        )
        .apply(bodyColor: text, displayColor: text),
    visualDensity: VisualDensity.compact,
    // No Material ripple anywhere: hover and press are a gold wash (see AppButtons, Pressable)
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    hoverColor: gold.withValues(alpha: 0.08),
    highlightColor: gold.withValues(alpha: 0.14),
    focusColor: gold.withValues(alpha: 0.12),
    appBarTheme: AppBarTheme(backgroundColor: card, foregroundColor: text, elevation: 0, titleTextStyle: serif.copyWith(fontSize: 18)),
    iconTheme: IconThemeData(color: dark ? const Color(0xFFCFC6B4) : const Color(0xFF4A4F5C)),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
        hoverColor: gold.withValues(alpha: 0.12),
        highlightColor: gold.withValues(alpha: 0.18),
      ).copyWith(splashFactory: NoSplash.splashFactory, mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: text,
      unselectedLabelColor: hint,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.6),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w400, letterSpacing: 0.6),
      indicator: UnderlineTabIndicator(borderSide: BorderSide(color: gold, width: 2)),
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: border,
      overlayColor: WidgetStatePropertyAll(gold.withValues(alpha: 0.08)),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
      selectedColor: text,
      selectedTileColor: gold.withValues(alpha: dark ? 0.16 : 0.12),
      iconColor: hint,
    ),
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card), side: BorderSide(color: border, width: 0.8)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.subtleBackgroundByColor(seed, dark),
      selectedColor: gold.withValues(alpha: 0.22),
      side: BorderSide(color: border, width: 0.8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.chip)),
      labelStyle: TextStyle(color: text, fontSize: 12.5, letterSpacing: 0.3),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: dark ? const Color(0xFF14171E) : const Color(0xFFFFFEFB),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.input), borderSide: BorderSide(color: border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.input), borderSide: BorderSide(color: border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.input), borderSide: BorderSide(color: gold, width: 1.2)),
      labelStyle: TextStyle(color: hint, letterSpacing: 0.4),
      floatingLabelStyle: TextStyle(color: gold, letterSpacing: 0.4),
      hintStyle: TextStyle(fontSize: 13, color: hint.withValues(alpha: 0.8)),
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: gold, selectionColor: gold.withValues(alpha: 0.28), selectionHandleColor: gold),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: gold, linearTrackColor: border, circularTrackColor: Colors.transparent),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.ivory : hint),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? seed : border),
      trackOutlineColor: WidgetStatePropertyAll(border),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? gold : hint)),
    filledButtonTheme: FilledButtonThemeData(style: AppButtons.filled(seed)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: AppButtons.elevated(seed)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: AppButtons.outlined(dark ? gold : seed)),
    textButtonTheme: TextButtonThemeData(style: AppButtons.text(dark ? gold : seed)),
    segmentedButtonTheme: SegmentedButtonThemeData(
      // The chosen segment carries the house diamond, not a check mark
      selectedIcon: Transform.rotate(angle: 0.7854, child: Container(width: 6, height: 6, color: gold)),
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: seed,
        selectedForegroundColor: dark ? AppColors.ink : AppColors.ivory,
        overlayColor: gold.withValues(alpha: 0.10),
        foregroundColor: text,
        side: BorderSide(color: border, width: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.5),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? seed : Colors.transparent),
      checkColor: WidgetStatePropertyAll(dark ? AppColors.ink : AppColors.ivory),
      side: BorderSide(color: hint, width: 1.2),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      titleTextStyle: serif.copyWith(fontSize: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.dialog),
        side: BorderSide(color: gold.withValues(alpha: 0.55), width: 0.8),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.dropdown), side: BorderSide(color: border, width: 0.8)),
      textStyle: TextStyle(color: text, fontSize: 13.5),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(card),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.dropdown), side: BorderSide(color: border, width: 0.8))),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(gold.withValues(alpha: 0.35)),
      radius: const Radius.circular(4),
      thickness: const WidgetStatePropertyAll(6),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF242018) : AppColors.ink,
      contentTextStyle: const TextStyle(color: Color(0xFFF3ECDD), fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: 0.3),
      actionTextColor: AppColors.goldLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: AppColors.gold.withValues(alpha: 0.5), width: 0.8)),
      elevation: 6,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(color: dark ? const Color(0xFF2A261D) : AppColors.ink, borderRadius: BorderRadius.circular(4)),
      textStyle: const TextStyle(color: Color(0xFFF3ECDD), fontSize: 12, letterSpacing: 0.3),
    ),
  );
}

class MultiagentsApp extends StatefulWidget {
  const MultiagentsApp({super.key, required this.app});
  final AppController app;
  @override
  State<MultiagentsApp> createState() => _MultiagentsAppState();
}

class _MultiagentsAppState extends State<MultiagentsApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Quitting the app stops the backend it started, and with it the agents that backend launched
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await widget.app.shutdown();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => MaterialApp(
        title: 'Synetheon',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: app.messengerKey,
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        themeMode: app.themeMode,
        locale: Locale(I18n.lang),
        // The launch animation plays once over the first screen, then lifts
        home: LaunchSplash(
          // Leave the splash once connected, or when there is something to show the person
          ready: app.state != null ||
              app.connectFailed ||
              app.backend.status == BackendStatus.failed ||
              !(app.mode == ConnMode.local && app.backend.supported),
          child: app.state == null ? ConnectScreen(app: app) : Shell(app: app),
        ),
      ),
    );
  }
}
