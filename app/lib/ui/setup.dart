// The setup guide: before the app opens for the first time, walk a person who has never used a
// command-line agent through installing, logging in and testing each one — commands to copy, a
// live status that updates by itself, and a real one-line test turn. Settings can reopen it.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import 'widgets.dart';

class SetupTool {
  SetupTool(Map<String, dynamic> j)
    : id = j['id'] as String,
      name = j['name'] as String,
      role = j['role'] as String? ?? '',
      command = j['command'] as String,
      path = j['path'] as String?,
      kind = j['kind'] as String? ?? 'agent',
      installed = j['installed'] == true,
      version = j['version'] as String?,
      loggedIn = j['loggedIn'] as bool?,
      account = j['account'] as String?,
      install = [for (final x in (j['install'] as List? ?? const [])) '$x'],
      login = [for (final x in (j['login'] as List? ?? const [])) '$x'],
      check = j['check'] as String? ?? '',
      docs = j['docs'] as String? ?? '';
  final String id, name, role, command, kind, check, docs;
  final bool installed;
  final String? version, account, path;
  final bool? loggedIn;
  final List<String> install, login;
  bool get agent => kind == 'agent';
  bool get ready => installed && (!agent || loggedIn == true);
}

class SetupTest {
  SetupTest(Map<String, dynamic> j) : ok = j['ok'] == true, seconds = (j['seconds'] as num?)?.toDouble() ?? 0, reply = j['reply'] as String? ?? '';
  final bool ok;
  final double seconds;
  final String reply;
}

/// The shared state of the guide and the Settings list: status of every tool, test results.
class SetupModel extends ChangeNotifier {
  SetupModel(this.app);
  final AppController app;
  List<SetupTool>? tools;
  String? error;
  bool checking = false;
  final tests = <String, SetupTest>{};
  final testing = <String>{};

  SetupTool? tool(String id) => tools?.where((t) => t.id == id).firstOrNull;

  /// Tests: the status to show without a backend
  static Map<String, dynamic>? debugStatus;

  Future<void> refresh() async {
    if (debugStatus != null) {
      tools = [for (final t in (debugStatus!['tools'] as List)) SetupTool((t as Map).cast())];
      notifyListeners();
      return;
    }
    if (checking || app.api == null) return;
    checking = true;
    notifyListeners();
    try {
      final r = await app.api!.post('/api/setup/status', {});
      tools = [for (final t in ((r as Map)['tools'] as List)) SetupTool((t as Map).cast())];
      error = null;
    } catch (e) {
      error = '$e';
    } finally {
      checking = false;
      notifyListeners();
    }
  }

  Future<void> test(String id) async {
    if (testing.contains(id) || app.api == null) return;
    testing.add(id);
    tests.remove(id);
    notifyListeners();
    try {
      tests[id] = SetupTest(((await app.api!.post('/api/setup/test', {'id': id})) as Map).cast());
    } catch (e) {
      tests[id] = SetupTest({'ok': false, 'reply': '$e'});
    } finally {
      testing.remove(id);
      notifyListeners();
    }
  }
}

const _setupDoneKey = 'setup_done_v1';

/// True while the guide is open (tours wait for it)
final setupOpen = ValueNotifier(false);

/// On first launch (or with [force]): the guide, full window.
Future<void> showSetupWizard(BuildContext context, AppController app, {bool force = false}) async {
  if (setupOpen.value) return;
  if (!force && (app.prefs.getBool(_setupDoneKey) ?? false)) return;
  setupOpen.value = true;
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.35),
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (_, _, _) => _Wizard(app: app),
      transitionBuilder: (_, a, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: ScaleTransition(scale: Tween(begin: 0.98, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
      ),
    );
    await app.prefs.setBool(_setupDoneKey, true);
  } finally {
    setupOpen.value = false;
  }
}

bool setupSeen(AppController app) => app.prefs.getBool(_setupDoneKey) ?? false;

class _Wizard extends StatefulWidget {
  const _Wizard({required this.app});
  final AppController app;
  @override
  State<_Wizard> createState() => _WizardState();
}

class _WizardState extends State<_Wizard> {
  late final SetupModel m = SetupModel(widget.app);
  int _page = 0;
  Timer? _poll;
  static const _pages = ['welcome', 'git', 'claude', 'codex', 'gemini', 'done'];

  @override
  void initState() {
    super.initState();
    m.refresh();
    // While a tool page is open, notice by itself when the person has installed or logged in
    _poll = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_page > 0 && _page < _pages.length - 1) m.refresh();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    m.dispose();
    super.dispose();
  }

  void _go(int p) => setState(() => _page = p.clamp(0, _pages.length - 1));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    final size = MediaQuery.sizeOf(context);
    return Center(
      child: Material(
        color: theme.colorScheme.surface,
        elevation: 16,
        shadowColor: Colors.black54,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: gold.withValues(alpha: 0.55), width: 0.8)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: (size.width - 40).clamp(360.0, 920.0),
          height: (size.height - 40).clamp(480.0, 700.0),
          child: ListenableBuilder(
            listenable: m,
            builder: (context, _) => Column(
              children: [
                _Steps(page: _page, pages: _pages, model: m, onTap: _go),
                Divider(height: 1, color: gold.withValues(alpha: 0.35)),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0.02, 0), end: Offset.zero).animate(a), child: c)),
                    child: SingleChildScrollView(
                      key: ValueKey(_page),
                      padding: const EdgeInsets.fromLTRB(36, 26, 36, 26),
                      child: switch (_pages[_page]) {
                        'welcome' => _WelcomePage(model: m),
                        'done' => _DonePage(model: m),
                        final id => _ToolPage(model: m, id: id),
                      },
                    ),
                  ),
                ),
                Divider(height: 1, color: theme.dividerColor),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(_page == _pages.length - 1 ? tr('Close') : tr('Skip setup for now')),
                      ),
                      const Spacer(),
                      if (_page > 0) ...[OutlinedButton(onPressed: () => _go(_page - 1), child: Text(tr('Back'))), const SizedBox(width: 10)],
                      FilledButton(
                        onPressed: _page == _pages.length - 1 ? () => Navigator.of(context).pop() : () => _go(_page + 1),
                        child: Text(_page == 0 ? tr('Begin') : _page == _pages.length - 1 ? tr('Enter Synetheon') : tr('Next')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The step strip at the top: one numbered seal per page, ticked when that tool is ready.
class _Steps extends StatelessWidget {
  const _Steps({required this.page, required this.pages, required this.model, required this.onTap});
  final int page;
  final List<String> pages;
  final SetupModel model;
  final ValueChanged<int> onTap;
  static const _labels = {'welcome': 'Welcome', 'git': 'Git', 'claude': 'Claude Code', 'codex': 'Codex', 'gemini': 'Antigravity', 'done': 'Done'};
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    return Container(
      color: theme.colorScheme.surfaceContainerLowest,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          for (var i = 0; i < pages.length; i++) ...[
            if (i > 0) Expanded(child: Container(height: 0.8, color: i <= page ? gold : theme.dividerColor)),
            HoverInk(
              onTap: () => onTap(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    () {
                      final t = model.tool(pages[i]);
                      final done = t?.ready == true && (t!.agent ? model.tests[t.id]?.ok != false : true);
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i == page ? gold : (done ? gold.withValues(alpha: 0.18) : Colors.transparent),
                          border: Border.all(color: i <= page || done ? gold : theme.dividerColor),
                        ),
                        child: done && i != page
                            ? Icon(Icons.check_rounded, size: 14, color: gold)
                            : Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: i == page ? theme.colorScheme.surface : theme.hintColor)),
                      );
                    }(),
                    const SizedBox(height: 4),
                    Text(tr(_labels[pages[i]]!), style: TextStyle(fontSize: 11, color: i == page ? theme.colorScheme.onSurface : theme.hintColor)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WelcomePage extends StatelessWidget {
  const _WelcomePage({required this.model});
  final SetupModel model;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    final ink = theme.colorScheme.onSurface;
    Widget point(IconData i, String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: gold.withValues(alpha: 0.6), width: 0.8)),
            child: Icon(i, size: 18, color: gold),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(title), style: AppFonts.title.copyWith(fontSize: 15, color: ink)),
                const SizedBox(height: 3),
                Text(tr(body), style: TextStyle(fontSize: 13, height: 1.65, color: ink.withValues(alpha: 0.8))),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Image.asset('assets/logo.png', width: 52, height: 52, filterQuality: FilterQuality.medium),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Welcome to Synetheon'), style: AppFonts.title.copyWith(fontSize: 24, letterSpacing: 2, color: ink)),
                  Text(tr('About ten minutes to get your AI team ready'), style: TextStyle(color: theme.hintColor)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Ornament(color: gold, rules: 40),
        const SizedBox(height: 20),
        point(Icons.groups_outlined, 'What Synetheon does',
            'It runs several AI agents as one team on your computer. Each agent is a command-line program (a "CLI") from its maker, signed in with your own account and plan.'),
        point(Icons.terminal_outlined, 'What we will do together',
            'Install each CLI by pasting one command into Terminal, sign in once in the browser, then run a one-line test to be sure it answers. Every step checks itself here.'),
        point(Icons.key_outlined, 'What you need',
            'An account for each agent you want: Claude (Pro or Max), ChatGPT (Plus or Pro) for Codex, a Google account for Antigravity. One is enough to start; you can add the others later.'),
        point(Icons.public_rounded, 'No subscription?',
            'Skip the CLIs: Settings → Agents and models → Model providers lets agents run on an API key (DeepSeek, Qwen, Kimi, GLM, OpenAI-compatible…).'),
        if (model.error != null)
          Text(tr('Cannot reach the local backend yet: {e}', {'e': model.error!}), style: TextStyle(color: theme.colorScheme.error, fontSize: 12)),
      ],
    );
  }
}

/// How to open a terminal on this computer.
String _terminalHint() => switch (defaultTargetPlatform) {
  TargetPlatform.macOS => 'Open Terminal: press ⌘ Space, type “Terminal”, press Return.',
  TargetPlatform.windows => 'Open PowerShell: press the Windows key, type “PowerShell”, press Enter.',
  _ => 'Open a terminal (Ctrl Alt T on most Linux desktops).',
};

class _ToolPage extends StatelessWidget {
  const _ToolPage({required this.model, required this.id});
  final SetupModel model;
  final String id;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    final ink = theme.colorScheme.onSurface;
    final t = model.tool(id);
    if (t == null) {
      return model.error != null
          ? EmptyNote(tr('Cannot reach the local backend yet: {e}', {'e': model.error!}))
          : const Padding(padding: EdgeInsets.all(60), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    }
    final test = model.tests[id];
    var n = 0;
    Widget step(String title, {String? body, List<String> commands = const [], Widget? action, bool done = false}) {
      n++;
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: done ? gold : Colors.transparent, border: Border.all(color: gold, width: 0.9)),
              child: done
                  ? Icon(Icons.check_rounded, size: 15, color: theme.colorScheme.surface)
                  : Text('$n', style: TextStyle(fontSize: 12.5, color: gold, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr(title), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
                  if (body != null) ...[const SizedBox(height: 4), Text(tr(body), style: TextStyle(fontSize: 12.5, height: 1.6, color: ink.withValues(alpha: 0.78)))],
                  for (final c in commands) ...[const SizedBox(height: 8), CommandBlock(c)],
                  if (action != null) ...[const SizedBox(height: 10), action],
                ],
              ),
            ),
          ],
        ),
      );
    }

    final steps = <Widget>[
      step('Open a terminal', body: _terminalHint(), done: t.installed),
      if (t.installed)
        step('Installed', body: tr('{name} {version} is installed at {path}.', {'name': t.name, 'version': t.version ?? '', 'path': t.path ?? t.command}), done: true)
      else
        step('Paste this command and press Return', body: 'It downloads and installs the official program. When it finishes, come back here — this page notices by itself.', commands: t.install),
      if (t.agent && t.installed && t.loggedIn != true)
        step(
          'Sign in',
          body: id == 'gemini'
              ? 'Run this, choose “Sign in with Google” and finish in the browser that opens. Then type /quit (or press Ctrl C twice) to leave.'
              : id == 'codex'
              ? 'Run this and choose “Sign in with ChatGPT”; finish in the browser that opens.'
              : 'Run this and finish signing in to your Claude account in the browser that opens.',
          commands: t.login,
        ),
      if (t.agent && t.loggedIn == true) step('Signed in', body: t.account ?? 'Signed in', done: true),
      if (t.agent && t.ready)
        step(
          'Test the connection',
          body: 'One real, one-line turn: the agent is asked to reply “OK”. It uses a few tokens of your plan.',
          done: test?.ok == true,
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FilledButton.icon(
                icon: model.testing.contains(id)
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.bolt_rounded, size: 18),
                label: Text(model.testing.contains(id) ? tr('Testing…') : tr('Run the test')),
                onPressed: model.testing.contains(id) ? null : () => model.test(id),
              ),
              if (test != null) ...[const SizedBox(height: 10), _TestResult(test: test)],
            ],
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.name, style: AppFonts.title.copyWith(fontSize: 22, letterSpacing: 1.5, color: ink)),
                  const SizedBox(height: 2),
                  Text(tr(t.role), style: TextStyle(color: theme.hintColor)),
                ],
              ),
            ),
            StatusSeal(tool: t, test: test),
          ],
        ),
        const SizedBox(height: 18),
        Ornament(color: gold, rules: 40),
        const SizedBox(height: 20),
        ...steps,
        Row(
          children: [
            OutlinedButton.icon(
              icon: model.checking ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.refresh_rounded, size: 16),
              label: Text(tr('Check again')),
              onPressed: model.checking ? null : model.refresh,
            ),
            const SizedBox(width: 10),
            TextButton.icon(
              icon: const Icon(Icons.open_in_new_rounded, size: 15),
              label: Text(tr('Official guide')),
              onPressed: () => launchUrl(Uri.parse(t.docs), mode: LaunchMode.externalApplication),
            ),
          ],
        ),
        if (t.agent) ...[
          const SizedBox(height: 14),
          Text(tr('Not using {name}? Press Next — you can come back from Settings any time.', {'name': t.name}), style: TextStyle(fontSize: 12, color: theme.hintColor)),
        ],
      ],
    );
  }
}

class _TestResult extends StatelessWidget {
  const _TestResult({required this.test});
  final SetupTest test;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = test.ok ? Palette.green : Palette.red;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.withValues(alpha: 0.5), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(test.ok ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded, size: 18, color: c),
              const SizedBox(width: 8),
              Text(
                test.ok ? tr('Connected — answered in {s} s', {'s': test.seconds.toStringAsFixed(1)}) : tr('No answer — see the message below'),
                style: TextStyle(fontWeight: FontWeight.w600, color: c),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(test.reply, style: TextStyle(fontFamily: 'Menlo', fontSize: 11.5, color: theme.hintColor, height: 1.45)),
        ],
      ),
    );
  }
}

/// A command to paste: monospace on ink, with a copy button that says when it copied.
class CommandBlock extends StatefulWidget {
  const CommandBlock(this.command, {super.key});
  final String command;
  @override
  State<CommandBlock> createState() => _CommandBlockState();
}

class _CommandBlockState extends State<CommandBlock> {
  bool _copied = false;
  @override
  Widget build(BuildContext context) {
    final comment = widget.command.startsWith('#');
    final gold = AppColors.goldLight;
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF161A22),
        borderRadius: BorderRadius.circular(AppRadius.input),
        border: Border.all(color: gold.withValues(alpha: 0.35), width: 0.8),
      ),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      child: Row(
        children: [
          Text(comment ? '' : r'$ ', style: TextStyle(fontFamily: 'Menlo', fontSize: 13, color: gold.withValues(alpha: 0.8))),
          Expanded(
            child: SelectableText(
              widget.command,
              style: TextStyle(fontFamily: 'Menlo', fontSize: 13, color: comment ? const Color(0xFF8B8676) : const Color(0xFFF1EBDD), height: 1.5),
            ),
          ),
          if (!comment)
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: gold, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
              icon: Icon(_copied ? Icons.check_rounded : Icons.content_copy_outlined, size: 15),
              label: Text(_copied ? tr('Copied') : tr('Copy'), style: const TextStyle(fontSize: 12.5)),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: widget.command));
                setState(() => _copied = true);
                Future.delayed(const Duration(seconds: 2), () {
                  if (mounted) setState(() => _copied = false);
                });
              },
            ),
        ],
      ),
    );
  }
}

/// Where a tool stands: not installed / installed / signed in / tested.
class StatusSeal extends StatelessWidget {
  const StatusSeal({super.key, required this.tool, this.test});
  final SetupTool tool;
  final SetupTest? test;
  @override
  Widget build(BuildContext context) {
    final (label, color) = !tool.installed
        ? ('Not installed', Palette.grey)
        : !tool.agent
        ? ('Ready', Palette.green)
        : tool.loggedIn != true
        ? ('Not signed in', Palette.yellow)
        : test?.ok == true
        ? ('Connected', Palette.green)
        : test != null
        ? ('Test failed', Palette.red)
        : ('Signed in', Palette.blue);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color.withValues(alpha: 0.6), width: 0.8),
      ),
      child: Text(tr(label), style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
    );
  }
}

class _DonePage extends StatelessWidget {
  const _DonePage({required this.model});
  final SetupModel model;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    final agents = (model.tools ?? []).where((t) => t.agent).toList();
    final ready = agents.where((t) => t.ready).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 6),
        Image.asset('assets/logo.png', width: 64, height: 64, filterQuality: FilterQuality.medium),
        const SizedBox(height: 14),
        Text(ready > 0 ? tr('Your team is ready') : tr('Almost there'), style: AppFonts.title.copyWith(fontSize: 22, letterSpacing: 2, color: theme.colorScheme.onSurface)),
        const SizedBox(height: 6),
        Text(
          ready > 0
              ? tr('{n} of {total} agents can work. Create a team next — the tour shows you where.', {'n': '$ready', 'total': '${agents.length}'})
              : tr('No agent is ready yet. You can still look around, or add a model API under Settings → Agents and models.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: theme.hintColor),
        ),
        const SizedBox(height: 18),
        Ornament(color: gold, rules: 40),
        const SizedBox(height: 18),
        SetupStatusList(app: model.app, model: model),
      ],
    );
  }
}

/// Every agent CLI with its status and a test button (the guide's last page and Settings).
class SetupStatusList extends StatefulWidget {
  const SetupStatusList({super.key, required this.app, this.model, this.compact = false});
  final AppController app;
  final SetupModel? model;
  final bool compact;
  @override
  State<SetupStatusList> createState() => _SetupStatusListState();
}

class _SetupStatusListState extends State<SetupStatusList> {
  late final SetupModel m = widget.model ?? (SetupModel(widget.app)..refresh());

  @override
  void dispose() {
    if (widget.model == null) m.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: m,
      builder: (context, _) {
        final tools = m.tools;
        if (tools == null) {
          return m.error != null ? Text(m.error!, style: TextStyle(color: theme.colorScheme.error)) : const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        return Column(
          children: [
            for (final t in tools.where((t) => t.agent || !widget.compact))
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: theme.dividerColor, width: 0.8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text(
                                [if (t.version != null) t.version!, if (t.account != null) t.account!].join(' · ').ifEmpty(tr(t.role)),
                                style: TextStyle(fontSize: 12, color: theme.hintColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        StatusSeal(tool: t, test: m.tests[t.id]),
                        if (t.agent && t.ready) ...[
                          const SizedBox(width: 8),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                            onPressed: m.testing.contains(t.id) ? null : () => m.test(t.id),
                            child: Text(m.testing.contains(t.id) ? tr('Testing…') : tr('Test')),
                          ),
                        ],
                      ],
                    ),
                    if (m.tests[t.id] != null) ...[const SizedBox(height: 8), _TestResult(test: m.tests[t.id]!)],
                  ],
                ),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.refresh_rounded, size: 15),
                label: Text(tr('Check again')),
                onPressed: m.checking ? null : m.refresh,
              ),
            ),
          ],
        );
      },
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
