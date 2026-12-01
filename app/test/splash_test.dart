// The launch animation lifts after its duration and leaves the first screen usable.
// MA_OUT=/tmp/shots flutter test test/splash_test.dart also saves stills of it.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiagents_app/core/i18n.dart';
import 'package:multiagents_app/main.dart';
import 'package:multiagents_app/ui/splash.dart';

Future<void> _font(String family, String path) async {
  final f = File(path);
  if (!f.existsSync()) return;
  await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())))).load();
}

void main() {
  setUpAll(() async {
    for (final fam in ['Roboto', 'PingFang SC', 'Songti SC']) {
      await _font(fam, '/System/Library/Fonts/Supplemental/Arial Unicode.ttf');
    }
    await I18n.load();
  });

  testWidgets('plays, then shows the first screen', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const key = ValueKey('root');
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(theme: appTheme(Brightness.light), home: const LaunchSplash(child: Scaffold(body: Center(child: Text('FIRST'))))),
    ));
    final out = Platform.environment['MA_OUT'];
    for (final ms in [300, 700, 1200, 1700, 2100, 2400]) {
      await tester.pump(Duration(milliseconds: ms == 300 ? 300 : 0));
      if (ms != 300) await tester.pump(Duration(milliseconds: ms - [300, 700, 1200, 1700, 2100, 2400][[300, 700, 1200, 1700, 2100, 2400].indexOf(ms) - 1]));
      if (out == null) continue;
      await tester.runAsync(() async {
        await precacheImage(const AssetImage('assets/logo.png'), tester.element(find.byType(LaunchSplash)));
      });
      await tester.pump();
      await tester.runAsync(() async {
        final img = await tester.renderObject<RenderRepaintBoundary>(find.byKey(key)).toImage(pixelRatio: 1);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(out).createSync(recursive: true);
        File('$out/splash_$ms.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await tester.pumpAndSettle();
    expect(find.text('FIRST'), findsOneWidget);
    expect(find.byType(CustomPaint).evaluate().where((e) => e.widget.toString().contains('_RingPainter')), isEmpty);
  });
}
