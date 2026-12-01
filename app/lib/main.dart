import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/controller.dart';
import 'core/i18n.dart';
import 'ui/shell.dart';
import 'ui/style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await I18n.load();
  // Shown on the licenses page next to the Flutter packages' own
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Synetheon', 'multiagents'], await rootBundle.loadString('assets/licenses/synetheon-LICENSE.txt'));
    yield LicenseEntryWithLineBreaks(['Bun'], await rootBundle.loadString('assets/licenses/bun-LICENSE.md'));
  });
  final prefs = await SharedPreferences.getInstance();
  final app = AppController(prefs);
  runApp(MultiagentsApp(app: app));
  app.connect();
  // Not awaited: the first run asks macOS for notification permission, which must not hold up the window
  unawaited(app.notifier.init());
}

ThemeData appTheme(Brightness b) {
  final dark = b == Brightness.dark;
  // pncs_app's brand colours and button styles (see ui/style.dart)
  final seed = AppColors.primaryByDark(dark);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: seed,
        primary: seed,
        brightness: b,
        surface: AppColors.cardBackgroundByColor(seed, dark),
      ).copyWith(
        surfaceContainerLowest: dark ? const Color(0xFF0E1016) : const Color(0xFFF6F8FA),
        surfaceContainerLow: AppColors.cardBackgroundByColor(seed, dark),
        surfaceContainerHigh: AppColors.subtleBackgroundByColor(seed, dark),
        surfaceContainerHighest: AppColors.subtleBackgroundByColor(seed, dark),
        error: AppColors.danger,
      );
  final border = AppColors.borderColorByColor(seed, dark);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    dividerColor: border,
    hintColor: dark ? const Color(0xFF8B949E) : const Color(0xFF656D76),
    scaffoldBackgroundColor: scheme.surface,
    fontFamily: 'PingFang SC',
    fontFamilyFallback: const ['Heiti SC', 'Hiragino Sans GB', 'Microsoft YaHei', 'Noto Sans CJK SC', 'sans-serif'],
    visualDensity: VisualDensity.compact,
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: AppColors.cardBackgroundByColor(seed, dark),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.input),
        borderSide: BorderSide(color: border),
      ),
      hintStyle: TextStyle(fontSize: 13, color: dark ? const Color(0xFF6E7681) : const Color(0xFF8C959F)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: AppButtons.filled(seed)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: AppButtons.elevated(seed)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: AppButtons.outlined(seed)),
    textButtonTheme: TextButtonThemeData(style: AppButtons.text(seed)),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: seed,
        selectedForegroundColor: Colors.white,
        foregroundColor: seed,
        side: BorderSide(color: seed, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    checkboxTheme: CheckboxThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.cardBackgroundByColor(seed, dark),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF1E293B) : const Color(0xFF0F172A),
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 6,
    ),
    tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 400)),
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
        home: app.state == null ? ConnectScreen(app: app) : Shell(app: app),
      ),
    );
  }
}
