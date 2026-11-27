import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/controller.dart';
import 'core/i18n.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await I18n.load();
  // Shown on the licenses page next to the Flutter packages' own
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Troika', 'multiagents'], await rootBundle.loadString('assets/licenses/troika-LICENSE.txt'));
    yield LicenseEntryWithLineBreaks(['Bun'], await rootBundle.loadString('assets/licenses/bun-LICENSE.md'));
  });
  final prefs = await SharedPreferences.getInstance();
  final app = AppController(prefs);
  runApp(MultiagentsApp(app: app));
  app.connect();
  // Not awaited: the first run asks macOS for notification permission, which must not hold up the window
  unawaited(app.notifier.init());
}

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF2F6FDE),
        brightness: b,
        surface: dark ? const Color(0xFF0D1117) : Colors.white,
      ).copyWith(
        primary: dark ? const Color(0xFF4C8DFF) : const Color(0xFF2F6FDE),
        surfaceContainerLowest: dark ? const Color(0xFF010409) : const Color(0xFFF6F8FA),
        surfaceContainerLow: dark ? const Color(0xFF161B22) : const Color(0xFFFFFFFF),
        surfaceContainerHigh: dark ? const Color(0xFF1C2128) : const Color(0xFFF3F4F6),
        surfaceContainerHighest: dark ? const Color(0xFF22272E) : const Color(0xFFEEF0F3),
      );
  final border = dark ? const Color(0xFF30363D) : const Color(0xFFD8DEE4);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    dividerColor: border,
    hintColor: dark ? const Color(0xFF8B949E) : const Color(0xFF656D76),
    scaffoldBackgroundColor: scheme.surface,
    fontFamilyFallback: const ['PingFang SC', 'Hiragino Sans GB', 'Microsoft YaHei', 'Noto Sans CJK SC'],
    visualDensity: VisualDensity.compact,
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: dark ? const Color(0xFF0D1117) : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: border),
      ),
      hintStyle: TextStyle(fontSize: 13, color: dark ? const Color(0xFF6E7681) : const Color(0xFF8C959F)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? const Color(0xFF161B22) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
        title: 'Troika',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: app.messengerKey,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: app.themeMode,
        locale: Locale(I18n.lang),
        home: app.state == null ? ConnectScreen(app: app) : Shell(app: app),
      ),
    );
  }
}
