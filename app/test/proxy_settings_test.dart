// Settings → Network proxy: read from and saved to the backend (POST /api/proxy/get, /api/proxy/save).
// A local HTTP server stands in for the backend.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiagents_app/core/api.dart';
import 'package:multiagents_app/core/controller.dart';
import 'package:multiagents_app/core/i18n.dart';
import 'package:multiagents_app/ui/dialogs.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBackend {
  late HttpServer server;
  Map<String, dynamic> proxy = {'enabled': true, 'port': 3067};
  final saves = <Map<String, dynamic>>[];
  bool listening = true;

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final body = await utf8.decoder.bind(req).join();
      Object? result;
      if (req.uri.path == '/api/proxy/get') {
        result = proxy;
      } else if (req.uri.path == '/api/proxy/save') {
        final b = jsonDecode(body) as Map<String, dynamic>;
        saves.add(b);
        proxy = {'enabled': b['enabled'], 'port': b['port']};
        result = {...proxy, 'listening': b['enabled'] == true ? listening : null};
      }
      req.response.headers.contentType = ContentType.json;
      req.response.statusCode = result == null ? 404 : 200;
      req.response.write(jsonEncode(result == null ? {'ok': false, 'error': 'unknown'} : {'ok': true, 'result': result}));
      await req.response.close();
    });
  }

  String get url => 'http://127.0.0.1:${server.port}';
}

void main() {
  late _FakeBackend backend;
  late AppController app;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await I18n.load();
  });

  setUp(() async {
    HttpOverrides.global = null; // real sockets to the local fake backend
    I18n.lang = 'zh';
    SharedPreferences.setMockInitialValues({'lang': 'zh'});
    app = AppController(await SharedPreferences.getInstance());
    backend = _FakeBackend();
    await backend.start();
    app.api = ApiClient(backend.url);
  });

  tearDown(() => backend.server.close(force: true));

  test('reads the setting; null when not connected or the backend has no such action', () async {
    final p = await loadProxySetting(app);
    expect(p!.enabled, isTrue);
    expect(p.port, 3067);
    app.api = null;
    expect(await loadProxySetting(app), isNull);
    app.api = ApiClient('${backend.url}/nothing-here');
    expect(await loadProxySetting(app), isNull);
  });

  test('saves what the person chose', () async {
    await saveProxySetting(app, const ProxySetting(true, 7890));
    await saveProxySetting(app, const ProxySetting(false, 7890));
    expect(backend.saves, [
      {'enabled': true, 'port': 7890},
      {'enabled': false, 'port': 7890},
    ]);
  });

  testWidgets('the settings dialog shows the proxy switch and port, and hides the port when off', (tester) async {
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(builder: (ctx) => TextButton(onPressed: () => appSettingsDialog(ctx, app, section: 'connection'), child: const Text('open'))),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('open'));
      await Future<void>.delayed(const Duration(milliseconds: 500)); // the dialog loads the setting first
    });
    await tester.pumpAndSettle();
    // The Connection page loads the setting once it is shown
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('网络代理'), findsOneWidget);
    final sw = find.widgetWithText(SwitchListTile, '让 agent 通过本机代理联网');
    expect(tester.widget<SwitchListTile>(sw).value, isTrue);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('proxy-port'))).controller!.text, '3067');

    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('proxy-port')), findsNothing);
    expect(tester.takeException(), isNull);
    // The HTTP client's idle-connection timer (15 s) was started under the fake clock
    await tester.pump(const Duration(seconds: 16));
  });
}
