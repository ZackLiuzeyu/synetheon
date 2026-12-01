// The app's dropdowns and buttons follow pncs_app: GlassDropdownButton everywhere
// (never Flutter's PopupMenuButton / DropdownButton), pill buttons in the brand colour.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiagents_app/core/i18n.dart';
import 'package:multiagents_app/core/models.dart';
import 'package:multiagents_app/main.dart';
import 'package:multiagents_app/ui/agents.dart';
import 'package:multiagents_app/ui/widgets.dart';

Widget _host(Widget child, {Brightness brightness = Brightness.light, Size size = const Size(1200, 800)}) => MediaQuery(
  data: MediaQueryData(size: size),
  child: MaterialApp(
    theme: ThemeData(brightness: brightness),
    home: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await I18n.load();
    I18n.lang = 'en';
  });

  group('GlassDropdownButton', () {
    testWidgets('opens, marks the selected item and reports the choice', (tester) async {
      String? picked;
      await tester.pumpWidget(
        _host(
          GlassDropdownButton<String>(
            icon: const Icon(Icons.more_horiz),
            selectedValue: 'b',
            items: const [
              GlassDropdownItem(value: 'a', label: 'Alpha'),
              GlassDropdownItem(value: 'b', label: 'Beta'),
            ],
            onSelected: (v) => picked = v,
          ),
        ),
      );
      expect(find.text('Alpha'), findsNothing);
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      expect(find.text('Alpha'), findsOneWidget);
      // the selected entry carries the gold diamond (a rotated square)
      expect(find.descendant(of: find.widgetWithText(GlassDropdownItemWidget<String>, 'Beta'), matching: find.byType(Transform)), findsWidgets);
      expect(
        tester.widget<GlassDropdownItemWidget<String>>(find.widgetWithText(GlassDropdownItemWidget<String>, 'Beta')).isSelected,
        isTrue,
      );
      expect(
        tester.widget<GlassDropdownItemWidget<String>>(find.widgetWithText(GlassDropdownItemWidget<String>, 'Alpha')).isSelected,
        isFalse,
      );
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      expect(picked, 'a');
      expect(find.text('Alpha'), findsNothing, reason: 'menu closes after a choice');
    });

    testWidgets('a disabled item does nothing and keeps the menu open', (tester) async {
      String? picked;
      await tester.pumpWidget(
        _host(
          GlassDropdownButton<String>(
            icon: const Icon(Icons.more_horiz),
            items: const [
              GlassDropdownItem(value: 'a', label: 'Alpha', enabled: false),
              GlassDropdownItem(value: 'b', label: 'Beta', dividerBefore: true),
            ],
            onSelected: (v) => picked = v,
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      expect(find.byType(Divider), findsOneWidget);
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      expect(picked, isNull);
      expect(find.text('Alpha'), findsOneWidget);
    });

    testWidgets('tapping outside closes without choosing', (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        _host(
          GlassDropdownButton<int>(
            icon: const Icon(Icons.more_horiz),
            items: const [GlassDropdownItem(value: 1, label: 'One')],
            onSelected: (_) => calls++,
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('One'), findsNothing);
      expect(calls, 0);
    });

    testWidgets('opens upward when there is no room below', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomLeft,
              child: GlassDropdownButton<int>(
                icon: const Icon(Icons.more_horiz),
                items: [for (var i = 0; i < 6; i++) GlassDropdownItem(value: i, label: 'Item $i')],
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      final button = tester.getTopLeft(find.byIcon(Icons.more_horiz));
      expect(tester.getBottomLeft(find.text('Item 5')).dy, lessThan(button.dy));
    });

    testWidgets('a disabled button does not open', (tester) async {
      await tester.pumpWidget(
        _host(
          GlassDropdownButton<int>(
            enabled: false,
            customButton: const Text('Pick me'),
            items: const [GlassDropdownItem(value: 1, label: 'One')],
            onSelected: (_) {},
          ),
        ),
      );
      await tester.tap(find.text('Pick me'));
      await tester.pumpAndSettle();
      expect(find.text('One'), findsNothing);
    });

    testWidgets('works in dark mode and at phone width', (tester) async {
      await tester.pumpWidget(
        _host(
          GlassDropdownButton<int>(
            icon: const Icon(Icons.more_horiz),
            items: const [GlassDropdownItem(value: 1, label: 'A rather long menu entry label', icon: Icons.add)],
            onSelected: (_) {},
          ),
          brightness: Brightness.dark,
          size: const Size(390, 800),
        ),
      );
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();
      expect(find.text('A rather long menu entry label'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Pick', () {
    testWidgets('shows the current label and changes value through the menu', (tester) async {
      int? value = 1;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, set) => SizedBox(
              width: 240,
              child: Pick<int?>(
                value: value,
                items: const [(null, 'Unassigned'), (1, 'Engineer'), (2, 'Reviewer')],
                onChanged: (v) => set(() => value = v),
              ),
            ),
          ),
        ),
      );
      expect(find.text('Engineer'), findsOneWidget);
      await tester.tap(find.text('Engineer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unassigned'));
      await tester.pumpAndSettle();
      expect(value, isNull, reason: 'a null option can be chosen');
      expect(find.text('Unassigned'), findsOneWidget);
    });

    testWidgets('a value missing from the options shows the hint instead of throwing', (tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 240,
            child: Pick<String>(value: 'gone', items: const [('a', 'A')], hint: 'Choose…', onChanged: (_) {}),
          ),
        ),
      );
      expect(find.text('Choose…'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no onChanged means read-only', (tester) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 240,
            child: Pick<String>(value: 'a', items: [('a', 'A'), ('b', 'B')], onChanged: null),
          ),
        ),
      );
      await tester.tap(find.text('A'));
      await tester.pumpAndSettle();
      expect(find.text('B'), findsNothing);
    });
  });

  group('agent actions menu', () {
    test('a released agent can only be inspected or removed', () {
      final items = agentMenuItems(Slot({'id': 1, 'task_state': 'released'}));
      final enabled = items.where((i) => i.enabled).map((i) => i.value).toSet();
      expect(enabled, {'activity', 'remove'});
      expect(items.last.textColor, AppColors.danger);
    });

    test('pause/resume and offline/online follow the agent state', () {
      final busy = agentMenuItems(Slot({'id': 1, 'status': 'connected'})).map((i) => i.value);
      expect(busy, containsAll(['pause', 'take-offline']));
      final paused = agentMenuItems(Slot({'id': 1, 'paused': true})).map((i) => i.value);
      expect(paused, containsAll(['resume', 'bring-online']));
      expect(paused, isNot(contains('pause')));
    });
  });

  group('pncs_app look', () {
    testWidgets('classical look: ink-blue squared buttons with ivory text, gold-edged dialogs', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.light), home: const Placeholder()));
      final theme = Theme.of(tester.element(find.byType(Placeholder)));
      expect(theme.colorScheme.primary, AppColors.primaryLight);
      final filled = theme.filledButtonTheme.style!;
      expect(filled.backgroundColor!.resolve({}), AppColors.primaryLight);
      expect(filled.foregroundColor!.resolve({}), AppColors.ivory);
      expect((filled.shape!.resolve({}) as RoundedRectangleBorder).borderRadius, BorderRadius.circular(AppRadius.button));
      expect(theme.colorScheme.secondary, AppColors.gold);
      expect((theme.dialogTheme.shape as RoundedRectangleBorder).side.color.withValues(alpha: 1), AppColors.gold);
    });

    testWidgets('dark theme: gold buttons with ink text', (tester) async {
      await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark), home: const Placeholder()));
      final theme = Theme.of(tester.element(find.byType(Placeholder)));
      expect(theme.colorScheme.primary, AppColors.primaryDark);
      expect(theme.filledButtonTheme.style!.backgroundColor!.resolve({}), AppColors.primaryDark);
      expect(theme.filledButtonTheme.style!.foregroundColor!.resolve({}), AppColors.ink);
    });

    test('lib uses no Flutter popup menus or dropdowns (pncs_app rule: GlassDropdownButton only)', () {
      final banned = RegExp(r'\b(PopupMenuButton|PopupMenuItem|DropdownButton|DropdownMenu|DropdownMenuItem|showMenu)\b');
      final offenders = <String>[];
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final code = lines[i].split('//').first;
          if (banned.hasMatch(code)) offenders.add('${f.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
      expect(offenders, isEmpty);
    });
  });
}
