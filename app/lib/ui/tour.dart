// The guided tour: on a person's first visit to a screen, a card points at one control at a time —
// the screen dims round a spotlit target with a breathing gold ring, the card sits beside it with a
// small pointer, a diamond counter, Back / Next and Skip. Shown once per screen (Settings can
// replay it); only one tour is ever on screen. Modelled on pncs_app's onboarding coach marks.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import 'setup.dart';
import 'splash.dart';
import 'style.dart';

/// The controls the tours point at (each wraps its target in a [KeyedSubtree]).
class TourKeys {
  TourKeys._();
  static final sidebar = GlobalKey(debugLabel: 'tour-sidebar');
  static final newTeam = GlobalKey(debugLabel: 'tour-new-team');
  static final planMeter = GlobalKey(debugLabel: 'tour-plan');
  static final settings = GlobalKey(debugLabel: 'tour-settings');
  static final preview = GlobalKey(debugLabel: 'tour-preview');
  static final sessionBar = GlobalKey(debugLabel: 'tour-session-bar');
  static final tabs = GlobalKey(debugLabel: 'tour-tabs');
  static final composer = GlobalKey(debugLabel: 'tour-composer');
  // Chat
  static final chatToolbar = GlobalKey(debugLabel: 'tour-chat-toolbar');
  static final chatList = GlobalKey(debugLabel: 'tour-chat-list');
  static final chatTo = GlobalKey(debugLabel: 'tour-chat-to');
  static final chatQuick = GlobalKey(debugLabel: 'tour-chat-quick');
  static final chatInput = GlobalKey(debugLabel: 'tour-chat-input');
  static final chatSend = GlobalKey(debugLabel: 'tour-chat-send');
  // Activity
  static final actFilters = GlobalKey(debugLabel: 'tour-act-filters');
  static final actSettings = GlobalKey(debugLabel: 'tour-act-settings');
  static final actApprovals = GlobalKey(debugLabel: 'tour-act-approvals');
  static final actList = GlobalKey(debugLabel: 'tour-act-list');
  // Changes
  static final chgShowing = GlobalKey(debugLabel: 'tour-chg-showing');
  static final chgBranch = GlobalKey(debugLabel: 'tour-chg-branch');
  static final chgPr = GlobalKey(debugLabel: 'tour-chg-pr');
  static final chgList = GlobalKey(debugLabel: 'tour-chg-list');
  static final chgCommit = GlobalKey(debugLabel: 'tour-chg-commit');
  // Terminal
  static final termNew = GlobalKey(debugLabel: 'tour-term-new');
  static final termTabs = GlobalKey(debugLabel: 'tour-term-tabs');
  static final termBody = GlobalKey(debugLabel: 'tour-term-body');
}

class TourStep {
  const TourStep({required this.target, required this.icon, required this.title, required this.body});
  final GlobalKey target;
  final IconData icon;
  final String title;
  final String body;
}

/// The two tours: the main window, and a session the first time one is opened.
class Tours {
  Tours._();
  static List<TourStep> home() => [
    TourStep(
      target: TourKeys.newTeam,
      icon: Icons.groups_outlined,
      title: tr('Start with a team'),
      body: tr('Pick a project folder, say what the team should achieve and choose a template. Different AIs take the roles — research, analysis, review — and plan the work together.'),
    ),
    TourStep(
      target: TourKeys.sidebar,
      icon: Icons.view_sidebar_outlined,
      title: tr('Sessions and project files'),
      body: tr('Every team is a session: active, paused and archived ones are listed here, each with its ··· menu. Below, the project\'s files — click one to preview it.'),
    ),
    TourStep(
      target: TourKeys.planMeter,
      icon: Icons.data_usage_rounded,
      title: tr('Your plans at a glance'),
      body: tr('One ring per logged-in agent CLI: how much of its plan is used. Near the limit it turns red; an agent that runs out is paused and resumes by itself when the plan resets.'),
    ),
    TourStep(
      target: TourKeys.preview,
      icon: Icons.image_outlined,
      title: tr('Preview anything'),
      body: tr('Figures (PNG, TIFF, PDF…), Word and Excel files, slides, notebooks, audio and video open here — from the explorer, the chat or the Changes tab.'),
    ),
    TourStep(
      target: TourKeys.settings,
      icon: Icons.settings_outlined,
      title: tr('Make it yours'),
      body: tr('Language, light or dark, the typeface, plan gauges, model providers and agent CLIs. This tour can be replayed from here.'),
    ),
  ];

  static List<TourStep> session() => [
    TourStep(
      target: TourKeys.tabs,
      icon: Icons.tab_outlined,
      title: tr('Everything the team does'),
      body: tr('Chat, every tool call in Activity, file Changes, each Agent, the Plan, Cross-review verdicts, shared Knowledge and Usage — one tab each.'),
    ),
    TourStep(
      target: TourKeys.sessionBar,
      icon: Icons.tune_rounded,
      title: tr('You stay in charge'),
      body: tr('Pause or resume the whole team, raise your hand to interrupt, add an agent, or end the session.'),
    ),
    TourStep(
      target: TourKeys.composer,
      icon: Icons.edit_outlined,
      title: tr('Talk to the team'),
      body: tr('Write to everyone or to one agent. When a decision is yours — a topic, a plan, a final draft — they ask here and wait for your answer.'),
    ),
  ];

  /// The tour of one tab of a session, the first time it is opened.
  static List<TourStep> tab(String tab) => switch (tab) {
    'chat' => [
      TourStep(target: TourKeys.chatList, icon: Icons.forum_outlined, title: tr('The team talks here'),
          body: tr('Every message between the agents and you, newest at the bottom. Who wrote it and to whom is above each message; a coloured tag says what kind it is (task, review, feedback, done…). File names are links: click one to open it in the preview.')),
      TourStep(target: TourKeys.chatToolbar, icon: Icons.filter_list_rounded, title: tr('Filter the conversation'),
          body: tr('“System messages” adds what the orchestrator says (an agent paused, a plan ran out…). The menu shows only what one agent sent or received; the count on the right is what is shown.')),
      TourStep(target: TourKeys.chatTo, icon: Icons.alternate_email_rounded, title: tr('Choose who reads it'),
          body: tr('Everyone, or one agent. With one agent chosen, “Interrupt” appears: tick it to stop what that agent is doing so it answers you first.')),
      TourStep(target: TourKeys.chatQuick, icon: Icons.bolt_rounded, title: tr('Quick messages'),
          body: tr('Ready-made instructions you send often — report progress, wrap up, explain your plan — one click each.')),
      TourStep(target: TourKeys.chatInput, icon: Icons.edit_outlined, title: tr('Write your message'),
          body: tr('Enter sends, Shift+Enter starts a new line. Mention a file by its name and the agents open it. When the team waits for your decision, answer here.')),
      TourStep(target: TourKeys.chatSend, icon: Icons.send_rounded, title: tr('Send'),
          body: tr('Or press Enter. An agent busy with a step reads your message as soon as the step ends (at once with Interrupt).')),
    ],
    'activity' => [
      TourStep(target: TourKeys.actApprovals, icon: Icons.verified_user_outlined, title: tr('Approvals wait here'),
          body: tr('When an agent wants to do something outside its permissions — a command outside the project, a network call — a card appears here: Allow once, Always allow that kind, or Deny. Unanswered ones remind you after 10 minutes.')),
      TourStep(target: TourKeys.actFilters, icon: Icons.tune_rounded, title: tr('Choose what to see'),
          body: tr('One agent or all of them. “Team messages” adds their chat tool calls; “Thinking” shows their reasoning between steps. The number is how many steps are shown.')),
      TourStep(target: TourKeys.actSettings, icon: Icons.settings_outlined, title: tr('Agent settings'),
          body: tr('Model, reasoning effort, how much the agent may do without asking (approval mode) and its token limit — for the agent chosen on the left.')),
      TourStep(target: TourKeys.actList, icon: Icons.timeline_rounded, title: tr('Every step, as it happens'),
          body: tr('Each read, edit, command and search with its result. Click a step to open it: edits show their diff, commands their output. Text can be selected and copied. When you scroll up, a button brings you back to the newest step.')),
    ],
    'changes' => [
      TourStep(target: TourKeys.chgShowing, icon: Icons.call_split_rounded, title: tr('Whose changes'),
          body: tr('The project folder, or the private workspace of an agent working on its own copy. “Merge into main folder” brings that agent\'s finished work into the project.')),
      TourStep(target: TourKeys.chgBranch, icon: Icons.account_tree_outlined, title: tr('Branches'),
          body: tr('The git branch you are on. Switch, create a branch for an experiment, or push it to GitHub.')),
      TourStep(target: TourKeys.chgPr, icon: Icons.merge_rounded, title: tr('Pull request'),
          body: tr('Turn the branch into a GitHub pull request (needs the GitHub CLI, gh). Once open, this shows its number and state.')),
      TourStep(target: TourKeys.chgList, icon: Icons.difference_outlined, title: tr('Changed files'),
          body: tr('Every file changed since the last commit, with lines added and removed. Click one to see its diff in the preview (pictures and PDFs are shown as they are now). Tick the ones to keep or discard.')),
      TourStep(target: TourKeys.chgCommit, icon: Icons.save_outlined, title: tr('Keep or discard'),
          body: tr('Write what changed and Commit to keep the ticked files as a version you can return to. Discard returns them to the last commit — new files are deleted; it cannot be undone.')),
    ],
    'terminal' => [
      TourStep(target: TourKeys.termNew, icon: Icons.add_rounded, title: tr('Open a terminal'),
          body: tr('A shell in the project folder — or in an agent\'s own workspace, from the menu. It runs with your own rights, outside the agents\' sandbox: install packages, run scripts, check results.')),
      TourStep(target: TourKeys.termTabs, icon: Icons.tab_outlined, title: tr('Several at once'),
          body: tr('Each terminal has a tab; switching tabs keeps them running. × closes one.')),
      TourStep(target: TourKeys.termBody, icon: Icons.terminal_outlined, title: tr('Type as usual'),
          body: tr('A real terminal: colours, history, Ctrl C. Select text to copy it. It keeps running while you look at other tabs, and works from a phone or the web view too.')),
    ],
    _ => const [],
  };
}

String _prefKey(String feature) => 'tour_shown_$feature';

/// Forget which tours were seen, so each shows again on its screen.
Future<void> resetTours(AppController app) async {
  for (final k in app.prefs.getKeys().where((k) => k.startsWith('tour_shown_')).toList()) {
    await app.prefs.remove(k);
  }
}

String? _activeTour;

/// Tours start by themselves on first visits (tests turn this off and force the ones they show)
bool toursAuto = true;

/// Show a tour once (or again with [force]); waits for the launch animation and a settled layout.
Future<void> showTourIfNeeded(BuildContext context, AppController app, String feature, List<TourStep> steps, {bool force = false}) async {
  if (steps.isEmpty || _activeTour != null) return;
  if (!force && (!toursAuto || (app.prefs.getBool(_prefKey(feature)) ?? false))) return;
  _activeTour = feature;
  try {
    while (!LaunchSplash.finished.value || setupOpen.value) {
      await Future.delayed(const Duration(milliseconds: 200));
    }
    await Future.delayed(const Duration(milliseconds: 450));
    if (!context.mounted) return;
    // Only the steps whose control is on screen now
    final shown = steps.where((s) => _rectOf(s.target) != null).toList();
    if (shown.isEmpty) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'tour',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) => _TourOverlay(steps: shown),
      transitionBuilder: (_, a, _, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
    );
    await app.prefs.setBool(_prefKey(feature), true);
  } finally {
    _activeTour = null;
  }
}

Rect? _rectOf(GlobalKey key) {
  final ctx = key.currentContext;
  final box = ctx?.findRenderObject() as RenderBox?;
  if (box == null || !box.attached || !box.hasSize || box.size.isEmpty) return null;
  final r = box.localToGlobal(Offset.zero) & box.size;
  return r.width < 2 || r.height < 2 ? null : r;
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({required this.steps});
  final List<TourStep> steps;
  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> with TickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  late final AnimationController _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 380))..value = 1;
  int _i = 0;
  Rect? _from;
  final _focus = FocusNode();

  @override
  void dispose() {
    _breath.dispose();
    _move.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _go(int to) {
    if (to < 0) return;
    if (to >= widget.steps.length) {
      Navigator.of(context).pop();
      return;
    }
    _from = _rectOf(widget.steps[_i].target);
    setState(() => _i = to);
    _move.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final gold = dark ? AppColors.goldLight : AppColors.gold;
    final step = widget.steps[_i];
    return KeyboardListener(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (e) {
        if (e is! KeyDownEvent) return;
        if (e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.enter) _go(_i + 1);
        if (e.logicalKey == LogicalKeyboardKey.arrowLeft) _go(_i - 1);
        if (e.logicalKey == LogicalKeyboardKey.escape) Navigator.of(context).pop();
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([_breath, _move]),
        builder: (context, _) {
          final size = MediaQuery.of(context).size;
          final to = _rectOf(step.target) ?? Rect.fromCenter(center: size.center(Offset.zero), width: 0, height: 0);
          final t = Curves.easeInOutCubic.transform(_move.value);
          final rect = Rect.lerp(_from ?? to, to, t)!.inflate(6);
          final breath = Curves.easeInOut.transform(_breath.value);
          return Material(
            type: MaterialType.transparency,
            child: Stack(
              children: [
                // The veil, with the target cut out; a click on it moves on
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _go(_i + 1),
                    child: CustomPaint(painter: _VeilPainter(hole: rect, color: Colors.black.withValues(alpha: dark ? 0.55 : 0.38))),
                  ),
                ),
                // The breathing gold ring round the target
                Positioned.fromRect(
                  rect: rect.inflate(2 + 3 * breath),
                  // A glow along the ring only: the spotlit control itself stays untinted
                  child: IgnorePointer(child: CustomPaint(painter: _RingGlow(color: gold, breath: breath))),
                ),
                _card(context, size, rect, step, gold, dark),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _card(BuildContext context, Size size, Rect target, TourStep step, Color gold, bool dark) {
    final theme = Theme.of(context);
    const w = 330.0, edge = 16.0, gap = 14.0;
    final last = _i == widget.steps.length - 1;
    // Below the target when there is room, otherwise above; beside it when the target is tall
    final tall = target.height > size.height * 0.5;
    double? left, top, bottom;
    var pointer = _Pointer.up;
    if (tall) {
      final roomRight = size.width - target.right;
      left = roomRight > w + gap + edge ? target.right + gap : (target.left - w - gap).clamp(edge, size.width - w - edge);
      pointer = roomRight > w + gap + edge ? _Pointer.left : _Pointer.right;
      top = (target.center.dy - 110).clamp(edge, size.height - 260);
    } else {
      left = (target.center.dx - w / 2).clamp(edge, size.width - w - edge);
      if (size.height - target.bottom > 240) {
        top = target.bottom + gap;
        pointer = _Pointer.up;
      } else {
        bottom = size.height - target.top + gap;
        pointer = _Pointer.down;
      }
    }
    final pointerAt = pointer == _Pointer.up || pointer == _Pointer.down
        ? (target.center.dx - left).clamp(22.0, w - 22.0)
        : (target.center.dy - (top ?? 0)).clamp(22.0, 180.0);
    final card = AppColors.cardBackground(context);
    final ink = theme.colorScheme.onSurface;
    return Positioned(
      left: left,
      top: top,
      bottom: bottom,
      width: w,
      child: GestureDetector(
        onTap: () {},
        child: CustomPaint(
          painter: _CardPainter(fill: card, line: gold.withValues(alpha: 0.6), pointer: pointer, at: pointerAt, dark: dark),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var k = 0; k < widget.steps.length; k++) ...[
                      Transform.rotate(
                        angle: 0.7854,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          width: k == _i ? 7 : 5,
                          height: k == _i ? 7 : 5,
                          decoration: BoxDecoration(
                            color: k <= _i ? gold : Colors.transparent,
                            border: Border.all(color: gold, width: 0.8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    const Spacer(),
                    Text('${_i + 1} / ${widget.steps.length}', style: TextStyle(fontSize: 11.5, color: gold, letterSpacing: 1)),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: tr('Skip the tour'),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, size: 16, color: theme.hintColor),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: gold.withValues(alpha: 0.7), width: 0.8)),
                      child: Icon(step.icon, size: 16, color: gold),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(step.title, style: AppFonts.title.copyWith(fontSize: 17, color: ink, letterSpacing: 1))),
                  ],
                ),
                const SizedBox(height: 10),
                Text(step.body, style: TextStyle(fontSize: 13, height: 1.7, color: ink.withValues(alpha: 0.82), letterSpacing: 0.3)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Skip'))),
                    const Spacer(),
                    if (_i > 0) ...[
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9)),
                        onPressed: () => _go(_i - 1),
                        child: Text(tr('Back')),
                      ),
                      const SizedBox(width: 8),
                    ],
                    FilledButton(
                      style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9)),
                      onPressed: () => _go(_i + 1),
                      child: Text(last ? tr('Got it') : tr('Next')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _Pointer { up, down, left, right }

class _RingGlow extends CustomPainter {
  _RingGlow({required this.color, required this.breath});
  final Color color;
  final double breath;
  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = color.withValues(alpha: 0.35 + 0.3 * breath)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..maskFilter = MaskFilter.blur(BlurStyle.outer, 6 + 6 * breath),
    );
    canvas.drawRRect(rr, Paint()..color = color.withValues(alpha: 0.95)..style = PaintingStyle.stroke..strokeWidth = 1.4);
  }

  @override
  bool shouldRepaint(_RingGlow o) => o.color != color || o.breath != breath;
}

/// The dimmed page with a rounded hole over the target.
class _VeilPainter extends CustomPainter {
  _VeilPainter({required this.hole, required this.color});
  final Rect hole;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final veil = Path()..addRect(Offset.zero & size);
    final cut = Path()..addRRect(RRect.fromRectAndRadius(hole, const Radius.circular(10)));
    canvas.drawPath(Path.combine(PathOperation.difference, veil, cut), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_VeilPainter o) => o.hole != hole || o.color != color;
}

/// The card: paper with a gold hairline, a soft shadow and a small pointer towards the target.
class _CardPainter extends CustomPainter {
  _CardPainter({required this.fill, required this.line, required this.pointer, required this.at, required this.dark});
  final Color fill, line;
  final _Pointer pointer;
  final double at;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    const r = 10.0, p = 8.0;
    final rr = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(r));
    final path = Path()..addRRect(rr);
    final tip = Path();
    switch (pointer) {
      case _Pointer.up:
        tip..moveTo(at - p, 0)..lineTo(at, -p)..lineTo(at + p, 0)..close();
      case _Pointer.down:
        tip..moveTo(at - p, size.height)..lineTo(at, size.height + p)..lineTo(at + p, size.height)..close();
      case _Pointer.left:
        tip..moveTo(0, at - p)..lineTo(-p, at)..lineTo(0, at + p)..close();
      case _Pointer.right:
        tip..moveTo(size.width, at - p)..lineTo(size.width + p, at)..lineTo(size.width, at + p)..close();
    }
    final shape = Path.combine(PathOperation.union, path, tip);
    canvas.drawShadow(shape, Colors.black.withValues(alpha: dark ? 0.8 : 0.5), 10, false);
    canvas.drawPath(shape, Paint()..color = fill);
    canvas.drawPath(shape, Paint()..color = line..style = PaintingStyle.stroke..strokeWidth = 0.8);
    // An inner hairline, as on a framed page
    canvas.drawRRect(rr.deflate(4), Paint()..color = line.withValues(alpha: 0.35)..style = PaintingStyle.stroke..strokeWidth = 0.6);
  }

  @override
  bool shouldRepaint(_CardPainter o) => o.fill != fill || o.line != line || o.pointer != pointer || o.at != at || o.dark != dark;
}
