import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiagents_app/core/controller.dart';
import 'package:multiagents_app/core/format.dart';
import 'package:multiagents_app/core/i18n.dart';
import 'package:multiagents_app/core/templates.dart';
import 'package:multiagents_app/ui/dialogs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('every research template is complete and assigns its plan to its own agents', () {
    for (final t in researchTemplates) {
      expect(t.agents.length, greaterThanOrEqualTo(3), reason: t.title);
      expect(t.skills, contains('medical-paper'));
      final names = t.agents.map((a) => a.name).toSet();
      for (final line in t.plan) {
        final m = RegExp(r'^([^:：]{1,60})[:：]\s*(.+)$').firstMatch(line);
        if (m != null) expect(names, contains(m[1]!.trim()), reason: '${t.title}: $line');
      }
      expect(t.agents.map((a) => a.type).toSet(), containsAll(['claude', 'codex', 'gemini']), reason: t.title);
    }
  });

  test('templates use preset roles: Codex researches and writes, Gemini analyses, Claude alone reviews', () {
    for (final t in researchTemplates) {
      for (final a in t.agents) {
        final p = rolePresetOf(a.role);
        expect(p, isNotNull, reason: '${t.title}: ${a.role} is not a preset role');
        expect(p!.reviewer, a.type == 'claude', reason: '${t.title}: ${a.name}');
      }
      expect(t.agents.firstWhere((a) => a.type == 'codex').role, roleLeadWriter, reason: t.title);
      expect(rolePresetOf(t.agents.firstWhere((a) => a.type == 'gemini').role)!.reviewer, isFalse);
    }
  });

  testWidgets('New team: picking a research template from the dropdown fills in agents and plan', (tester) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await I18n.load();
    I18n.lang = 'zh';
    SharedPreferences.setMockInitialValues({'lang': 'zh'});
    final app = AppController(await SharedPreferences.getInstance());
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) => TextButton(onPressed: () => newTeamDialog(ctx, app), child: const Text('open')))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // The default team: Codex researches, Gemini analyses, Claude reviews
    expect(find.text('调研 + 分析 + 审核（默认）'), findsOneWidget);
    expect(find.textContaining('Codex 调研'), findsOneWidget);
    await tester.tap(find.text('调研 + 分析 + 审核（默认）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('医学论文写作').last);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '主笔'), findsOneWidget);
    expect(find.widgetWithText(TextField, '统计分析'), findsOneWidget);
    expect(find.widgetWithText(TextField, '主编'), findsOneWidget);
    // The role button shows the preset's Chinese name; the role value stays the backend's preset
    expect(find.text('主编·审核'), findsWidgets);
    expect(find.textContaining('全部参考文献核查'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
