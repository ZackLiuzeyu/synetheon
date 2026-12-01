// Renders the main screens from a recorded dashboard state into PNGs, for a visual
// check without a device. The state is real session data, so it is not committed:
//
//   MA_STATE=/path/state.json MA_ACTIVITY=/path/activity.json MA_OUT=/tmp/shots \
//     flutter test test/render_test.dart
//
// Without MA_STATE the tests run on a small built-in state (layout smoke test only).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiagents_app/core/controller.dart';
import 'package:multiagents_app/core/i18n.dart';
import 'package:multiagents_app/core/models.dart';
import 'package:multiagents_app/main.dart';
import 'package:multiagents_app/ui/dialogs.dart';
import 'package:multiagents_app/ui/tour.dart';
import 'package:multiagents_app/ui/settings.dart';
import 'package:multiagents_app/ui/setup.dart';
import 'package:multiagents_app/ui/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _font(String family, String path) async {
  final f = File(path);
  if (!f.existsSync()) return;
  final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  await loader.load();
}

const _sample = {
  'sessionId': 'demo',
  'session': {
    'id': 'demo',
    'name': 'Demo session',
    'project_dir': '/tmp/demo',
    'status': 'active',
    'config': '{"human_gate":true}',
    'created_at': 1,
    'last_active_at': 1,
  },
  'sessions': [
    {
      'id': 'demo',
      'name': 'Demo session',
      'project_dir': '/tmp/demo',
      'status': 'active',
      'config': '{}',
      'created_at': 1,
      'last_active_at': 1,
    },
  ],
  'slots': [
    {
      'id': 1,
      'session_id': 'demo',
      'agent_type': 'claude',
      'display_name': 'Engineer',
      'role': 'Software Engineer',
      'status': 'connected',
      'task_state': 'working',
      'paused': false,
      'input_tokens': 12000,
      'output_tokens': 3400,
      'cache_read_tokens': 0,
      'cost_usd': 0.42,
    },
    {
      'id': 2,
      'session_id': 'demo',
      'agent_type': 'codex',
      'display_name': 'Reviewer',
      'role': 'Code Reviewer',
      'status': 'disconnected',
      'task_state': 'approved',
      'paused': false,
      'input_tokens': 0,
      'output_tokens': 0,
      'cache_read_tokens': 0,
      'cost_usd': 0,
      'context_snapshot':
          '{"workspace":{"path":"/tmp/wt/2-reviewer/paper","root":"/tmp/wt/2-reviewer","branch":"synetheon/demo/2-reviewer","base":"abc"}}',
    },
  ],
  'messages': [
    {
      'id': 1,
      'from_id': 'human',
      'to_slot_id': 1,
      'to_id': 'x',
      'text': 'Please fix **parser.ts** and run the tests.',
      'msg_type': 'chat',
      'sent_at': '2026-11-27T02:00:00Z',
    },
    {
      'id': 2,
      'from_id': 'p1',
      'from_slot_id': 1,
      'to_id': 'human',
      'text': 'Done — see `src/parser.ts:42`.\n\n- added tests\n- all green',
      'msg_type': 'task_complete',
      'sent_at': '2026-11-27T02:01:00Z',
    },
  ],
  'guardrails': [],
  'fileLocks': [],
  'fileOwnership': [],
  'plan': null,
  'knowledge': [],
  'reviews': [
    {
      'id': 'R1',
      'title': 'DEG analysis of GSE32591',
      'kind': 'analysis',
      'artifact': 'analysis/01_deg.R, results/deg_tubulointerstitium.tsv',
      'notes': 'Check the contrast direction and the probe mapping',
      'requested_by': {'slot': 2, 'name': 'Analyst', 'type': 'codex'},
      'reviewers': [
        {'slot': 1, 'name': 'Lead', 'type': 'claude'},
        {'slot': 3, 'name': 'Lit', 'type': 'gemini'},
      ],
      'round': 1,
      'status': 'disputed',
      'dispute': 'Reviewers disagree: Lead (accept) vs Lit (major)',
      'verdicts': [
        {
          'slot': 1,
          'name': 'Lead',
          'type': 'claude',
          'verdict': 'accept',
          'points': '1. Re-derived 455 up / 216 down in Python — identical.',
          'round': 1,
          'at': 1,
        },
        {
          'slot': 3,
          'name': 'Lit',
          'type': 'gemini',
          'verdict': 'major',
          'points': '1. [BLOCKING] Two samples are repeat biopsies of the same patient.',
          'round': 1,
          'at': 2,
        },
      ],
      'waiting_for': [],
      'reply': null,
      'decision': null,
      'updated_at': 3,
    },
  ],
  'approvals': [],
  'live': {},
  'limits': {},
  'managedSlots': [1],
  'brokerAlive': true,
  'brokerMissing': [],
  'humanGate': true,
  'qaMode': false,
  'awaitingHuman': false,
};

const _root = ValueKey('root');

const _setupStatus = {
  'os': 'darwin',
  'tools': [
    {'id': 'qwen', 'group': 'more', 'vendor': 'Alibaba', 'name': 'Qwen Code', 'role': "Alibaba's Qwen Code — sign in with a Qwen account or use an API key", 'command': 'qwen', 'kind': 'agent', 'installed': true, 'path': '/opt/homebrew/bin/qwen', 'version': '0.29.0', 'loggedIn': null, 'account': null, 'install': ['npm install -g @qwen-code/qwen-code'], 'login': ['qwen'], 'check': 'qwen --version', 'docs': ''},
    {'id': 'kimi', 'group': 'more', 'vendor': 'Moonshot', 'name': 'Kimi Code CLI', 'role': "Moonshot's Kimi agent in the terminal", 'command': 'kimi', 'kind': 'agent', 'installed': false, 'path': null, 'version': null, 'loggedIn': null, 'account': null, 'install': ['uv tool install kimi-cli'], 'login': ['kimi'], 'check': 'kimi --version', 'docs': ''},
    {'id': 'git', 'group': 'prerequisite', 'name': 'Git', 'role': 'Keeps every change the agents make, so you can see and undo it', 'command': 'git', 'kind': 'prerequisite', 'installed': true, 'path': '/usr/bin/git', 'version': 'git version 2.49.0', 'loggedIn': null, 'account': null, 'install': ['xcode-select --install'], 'login': [], 'check': 'git --version', 'docs': 'https://git-scm.com/downloads'},
    {'id': 'claude', 'group': 'core', 'name': 'Claude Code', 'role': "Anthropic's agent: careful review, editing and writing", 'command': 'claude', 'kind': 'agent', 'installed': true, 'path': '/opt/homebrew/bin/claude', 'version': '2.1.327 (Claude Code)', 'loggedIn': true, 'account': 'claude.ai', 'install': ['curl -fsSL https://claude.ai/install.sh | bash'], 'login': ['claude auth login'], 'check': 'claude auth status', 'docs': 'https://code.claude.com/docs/en/setup'},
    {'id': 'codex', 'group': 'core', 'name': 'Codex', 'role': "OpenAI's agent: research, code and long writing", 'command': 'codex', 'kind': 'agent', 'installed': true, 'path': '/opt/homebrew/bin/codex', 'version': 'codex-cli 0.170.0', 'loggedIn': false, 'account': null, 'install': ['npm install -g @openai/codex', '# or: brew install --cask codex'], 'login': ['codex login'], 'check': 'codex login status', 'docs': 'https://developers.openai.com/codex'},
    {'id': 'node', 'group': 'prerequisite', 'name': 'Node.js', 'role': 'Needed to install Codex with npm', 'command': 'node', 'kind': 'prerequisite', 'installed': true, 'path': '/opt/homebrew/bin/node', 'version': '23.11.0', 'loggedIn': null, 'account': null, 'install': ['brew install node'], 'login': [], 'check': 'node --version', 'docs': 'https://nodejs.org/'},
    {'id': 'gemini', 'group': 'core', 'name': 'Antigravity (Gemini)', 'role': "Google's agent: large analyses and data work", 'command': 'agy', 'kind': 'agent', 'installed': false, 'path': null, 'version': null, 'loggedIn': false, 'account': null, 'install': ['curl -fsSL https://antigravity.google/cli/install.sh | bash'], 'login': ['agy'], 'check': 'agy models', 'docs': 'https://antigravity.google/'},
  ],
};

void unawaitedDialog(Future<void> Function() f) {
  f();
}

void main() {
  late AppController app;
  final out = Platform.environment['MA_OUT'];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _font('Roboto', '/System/Library/Fonts/Supplemental/Arial Unicode.ttf');
    await _font('PingFang SC', '/System/Library/Fonts/Supplemental/Arial Unicode.ttf');
    await _font('Menlo', '/System/Library/Fonts/Supplemental/Arial Unicode.ttf');
    await _font('Songti SC', '/System/Library/Fonts/Supplemental/Songti.ttc');
    final root = Platform.environment['FLUTTER_ROOT'] ?? '/Users/liuzeyu/development/flutter';
    await _font('MaterialIcons', '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    await I18n.load();
    toursAuto = false;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'lang': 'zh', 'setup_done_v1': true, 'tour_shown_home': true, 'tour_shown_session': true, if (Platform.environment['MA_TOUR'] != null) 'tour_shown_home': false});
    app = AppController(await SharedPreferences.getInstance());
    final path = Platform.environment['MA_STATE'];
    final raw = path != null ? jsonDecode(File(path).readAsStringSync()) as Map : _sample;
    app.state = DashboardState(raw.cast());
    app.git = {
      'repo': true,
      'branch': 'main',
      'files': [
        {'path': 'paper/intro.md', 'status': 'modified', 'additions': 12, 'deletions': 3, 'binary': false},
        {'path': 'paper/figures/fig1.png', 'status': 'untracked', 'additions': null, 'deletions': null, 'binary': true},
        {'path': 'notes/old.txt', 'status': 'deleted', 'additions': 0, 'deletions': 8, 'binary': false},
      ],
    };
    app.branches = {
      'repo': true,
      'current': 'revise-intro',
      'remote': 'origin',
      'base': 'main',
      'gh': true,
      'branches': [
        {'name': 'main', 'current': false, 'upstream': 'origin/main', 'ahead': 0, 'behind': 0},
        {'name': 'revise-intro', 'current': true, 'upstream': 'origin/revise-intro', 'ahead': 2, 'behind': 0},
      ],
    };
    app.pr = {'number': 12, 'url': 'https://github.com/o/r/pull/12', 'state': 'OPEN', 'title': 'Revise the intro', 'isDraft': false};
    app.gitDiffs['paper/intro.md'] = {
      'diff': 'diff --git a/x b/x\n@@ -1,3 +1,4 @@\n Background\n-Old claim about IgE.\n+Revised claim about IgE, with citation.\n+New sentence.\n Methods\n',
      'binary': false,
      'truncated': false,
    };
    final act = Platform.environment['MA_ACTIVITY'];
    if (act != null) {
      app.activity.sid = app.state!.sessionId;
      app.activity.add([for (final e in jsonDecode(File(act).readAsStringSync()) as List) ActivityEntry((e as Map).cast())]);
    }
  });

  Future<void> shot(WidgetTester tester, String name, {Size size = const Size(1440, 900), bool settle = true}) async {
    if (settle) {
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    } else {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Asset images decode asynchronously: wait for them so they show in the picture
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    if (settle) await tester.pumpAndSettle(); else await tester.pump();
    final e = tester.takeException();
    if (e != null) fail(e is FlutterError ? e.toStringDeep() : '$e');
    if (out == null) return;
    await tester.runAsync(() async {
      final ro = tester.renderObject<RenderRepaintBoundary>(find.byKey(_root));
      final img = await ro.toImage(pixelRatio: 1);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      Directory(out).createSync(recursive: true);
      File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> boot(WidgetTester tester, Size size) async {
    // Report where a layout error comes from (the widget and its source line)
    final original = FlutterError.onError;
    FlutterError.onError = (d) {
      final where = d.toString().split('\n').where((l) => l.contains('error-causing') || l.contains('lib/ui/')).take(3).join(' | ');
      // ignore: avoid_print
      print('LAYOUT: ${d.exceptionAsString().split('\n').first} @ $where');
      original?.call(d);
    };
    addTearDown(() => FlutterError.onError = original);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _root,
        child: MultiagentsApp(app: app),
      ),
    );
  }

  for (final tab in kTabs) {
    testWidgets('desktop $tab', (tester) async {
      await boot(tester, const Size(1440, 900));
      app.setTab(tab);
      await shot(tester, 'desktop_$tab');
    });
  }

  for (final tab in kTabs) {
    testWidgets('phone $tab', (tester) async {
      await boot(tester, const Size(400, 860));
      app.setTab(tab);
      await shot(tester, 'phone_$tab');
    });
  }

  testWidgets('desktop welcome', (tester) async {
    app.state = DashboardState({..._sample, 'sessionId': null, 'session': null});
    await boot(tester, const Size(1440, 900));
    await shot(tester, 'desktop_welcome');
  });

  for (final dark in [false, true]) {
    testWidgets('dialog new team ${dark ? 'dark' : 'light'}', (tester) async {
      if (dark) app.setTheme(ThemeMode.dark);
      await boot(tester, const Size(1440, 900));
      await tester.pumpAndSettle();
      unawaitedDialog(() => newTeamDialog(tester.element(find.byType(Scaffold).first), app));
      await shot(tester, 'dialog_newteam_${dark ? 'dark' : 'light'}');
    });
  }

  testWidgets('dialog settings', (tester) async {
    await boot(tester, const Size(1440, 900));
    await tester.pumpAndSettle();
    unawaitedDialog(() => appSettingsDialog(tester.element(find.byType(Scaffold).first), app));
    await shot(tester, 'dialog_settings');
  });

  testWidgets('dropdown open', (tester) async {
    await boot(tester, const Size(1440, 900));
    app.setTab('chat');
    await tester.pumpAndSettle();
    final dd = find.byType(GlassDropdownButton<String>);
    if (dd.evaluate().isNotEmpty) {
      await tester.tap(dd.first);
      await tester.pumpAndSettle();
    }
    await shot(tester, 'dropdown_open');
  });

  for (final dark in [false, true]) {
    testWidgets('tour ${dark ? 'dark' : 'light'}', (tester) async {
      if (dark) app.setTheme(ThemeMode.dark);
      app.state = DashboardState({..._sample, 'sessionId': null, 'session': null});
      await boot(tester, const Size(1440, 900));
      // Frame by frame: an animation's first frame starts it, the next ones move it
      Future<void> frames(int ms) async {
        for (var t = 0; t < ms; t += 50) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }
      await frames(4000);
      final ctx = tester.element(find.byType(Scaffold).first);
      final done = showTourIfNeeded(ctx, app, 'home', Tours.home(), force: true);
      await frames(1500);
      await shot(tester, 'tour_1_${dark ? 'dark' : 'light'}', settle: false);
      for (var k = 0; k < 2; k++) {
        await tester.tap(find.text(tr('Next')));
        await frames(700);
      }
      await shot(tester, 'tour_3_${dark ? 'dark' : 'light'}', settle: false);
      await tester.tap(find.text(tr('Skip')));
      await frames(600);
      await done;
    });
  }

  for (final sec in ['appearance', 'agents', 'connection', 'remote', 'help', 'about']) {
    testWidgets('settings $sec', (tester) async {
      SetupModel.debugStatus = _setupStatus;
      await boot(tester, const Size(1440, 900));
      await tester.pumpAndSettle();
      settingsWindow(tester.element(find.byType(Scaffold).first), app, section: sec);
      await shot(tester, 'settings_$sec');
    });
  }

  for (final dark in [false, true]) {
    testWidgets('setup guide ${dark ? 'dark' : 'light'}', (tester) async {
      if (dark) app.setTheme(ThemeMode.dark);
      SetupModel.debugStatus = _setupStatus;
      await boot(tester, const Size(1440, 900));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      final done = showSetupWizard(tester.element(find.byType(Scaffold).first), app, force: true);
      await tester.pumpAndSettle();
      await shot(tester, 'setup_0_${dark ? 'dark' : 'light'}');
      await tester.tap(find.text(tr('Begin')).last);
      await tester.pumpAndSettle();
      await shot(tester, 'setup_1_${dark ? 'dark' : 'light'}');
      // Open one card to see its steps
      await tester.tap(find.text('Codex').first);
      await tester.pumpAndSettle();
      await shot(tester, 'setup_2_${dark ? 'dark' : 'light'}');
      await tester.tap(find.text(tr('Enter Synetheon')).last);
      await tester.pumpAndSettle();
      await done;
    });
  }

  for (final tab in ['chat', 'activity', 'changes', 'terminal', 'agents', 'plan', 'reviews', 'knowledge', 'files', 'stats']) {
    testWidgets('tab tour $tab', (tester) async {
      await boot(tester, const Size(1440, 900));
      app.setTab(tab);
      Future<void> frames(int ms) async {
        for (var t = 0; t < ms; t += 50) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }
      await frames(4000);
      final done = showTourIfNeeded(tester.element(find.byType(Scaffold).first), app, 'tab_$tab', Tours.tab(tab), force: true);
      await frames(1500);
      await shot(tester, 'tabtour_${tab}_1', settle: false);
      if (find.text(tr('Next')).evaluate().isNotEmpty) {
        await tester.tap(find.text(tr('Next')));
        await frames(700);
        await shot(tester, 'tabtour_${tab}_2', settle: false);
      }
      await tester.tap(find.text(tr('Skip')));
      await frames(600);
      await done;
    });
  }

  testWidgets('short window tour', (tester) async {
    await boot(tester, const Size(1440, 650));
    app.setTab('stats');
    Future<void> frames(int ms) async {
      for (var t = 0; t < ms; t += 50) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
    await frames(4000);
    final done = showTourIfNeeded(tester.element(find.byType(Scaffold).first), app, 'tab_stats', Tours.tab('stats'), force: true);
    await frames(1500);
    await tester.tap(find.text(tr('Next')));
    await frames(1500);
    await shot(tester, 'short_stats_2', settle: false);
    // The spotlit control and the whole card are inside the window
    final box = TourKeys.useAgents.currentContext!.findRenderObject() as RenderBox;
    final r = box.localToGlobal(Offset.zero) & box.size;
    expect(r.top, lessThan(650));
    expect(r.bottom, greaterThan(0));
    await tester.tap(find.text(tr('Skip')));
    await frames(600);
    await done;
  });

  testWidgets('dark agents', (tester) async {
    app.setTheme(ThemeMode.dark);
    await boot(tester, const Size(1440, 900));
    app.setTab('agents');
    await shot(tester, 'dark_agents');
  });

  test('bare file names become links; code, links and URLs stay as they are', () {
    expect(linkFiles('see parser.ts:42 now'), 'see [parser.ts:42](mafile:parser.ts#L42) now');
    expect(linkFiles('in `src/a.ts` and [x](http://h/b.md)'), 'in `src/a.ts` and [x](http://h/b.md)');
    expect(linkFiles('https://example.com/readme.md'), 'https://example.com/readme.md');
    expect(linkFiles('论文/初稿.docx 已更新'), '[论文/初稿.docx](mafile:${Uri.encodeComponent('论文/初稿.docx')}) 已更新');
  });
}
