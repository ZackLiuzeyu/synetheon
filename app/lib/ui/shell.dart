import 'dart:async';
import 'update_dialog.dart';
import '../core/update.dart' show updatesSupported;
import 'reviews.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/backend.dart';
import '../core/controller.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'activity.dart';
import 'agents.dart';
import 'changes.dart';
import 'chat.dart';
import 'dialogs.dart';
import 'files.dart';
import 'panels.dart';
import 'refs.dart';
import 'terminal.dart';
import 'setup.dart';
import 'splash.dart';
import 'tour.dart';
import 'widgets.dart';

class Shell extends StatefulWidget {
  const Shell({super.key, required this.app});
  final AppController app;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _explorerKey = GlobalKey<ExplorerState>();
  double _leftW = 270, _rightW = 400;
  bool _leftOpen = true, _rightOpen = true;
  String? _lastDiff;
  String _rightTab = 'preview';
  bool _sessionsOpen = true;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    final p = app.prefs;
    _leftW = p.getDouble('leftW') ?? _leftW;
    _rightW = p.getDouble('rightW') ?? _rightW;
    _leftOpen = p.getBool('leftOpen') ?? true;
    _rightOpen = p.getBool('rightOpen') ?? true;
    // Like Medivia: a quiet update check a few seconds after the window is up (release builds)
    if (!kDebugMode && updatesSupported) {
      _updateCheck = Timer(const Duration(seconds: 3), () {
        if (mounted) checkForUpdatesQuietly(context, app);
      });
    }
  }

  Timer? _updateCheck;

  @override
  void dispose() {
    _updateCheck?.cancel();
    super.dispose();
  }

  bool _homeTourAsked = false, _sessionTourAsked = false;
  String? _lastTourTab;

  /// First visit: the main window's tour, then the session tour the first time one is open
  void _maybeTours() {
    if (app.tourRequested) {
      app.tourRequested = false;
      _homeTourAsked = _sessionTourAsked = false;
      _lastTourTab = null;
    }
    if (!_homeTourAsked) {
      _homeTourAsked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // First launch on the computer that runs the agents: the setup guide comes first
        if (!kIsWeb && app.mode == ConnMode.local && !setupSeen(app)) {
          while (!LaunchSplash.finished.value) {
            await Future.delayed(const Duration(milliseconds: 200));
          }
          if (mounted) await showSetupWizard(context, app);
        }
        if (mounted) showTourIfNeeded(context, app, 'home', Tours.home());
      });
    } else if (!_sessionTourAsked && app.state?.session != null) {
      _sessionTourAsked = true;
      _lastTourTab = app.activeTab;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Future.delayed(const Duration(milliseconds: 600));
        if (!mounted) return;
        await showTourIfNeeded(context, app, 'session', Tours.session());
        // …then the tab that is open
        if (mounted) await showTourIfNeeded(context, app, 'tab_${app.activeTab}', Tours.tab(app.activeTab));
      });
    } else if (_sessionTourAsked && app.state?.session != null && app.activeTab != _lastTourTab) {
      // Each tab explains its own controls the first time it is opened
      final tab = _lastTourTab = app.activeTab;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted && app.activeTab == tab) showTourIfNeeded(context, app, 'tab_$tab', Tours.tab(tab));
      });
    }
  }

  void _toggle(bool left, bool narrow) {
    if (narrow) {
      left ? _scaffold.currentState?.openDrawer() : _scaffold.currentState?.openEndDrawer();
      return;
    }
    setState(() => left ? _leftOpen = !_leftOpen : _rightOpen = !_rightOpen);
    app.prefs.setBool(left ? 'leftOpen' : 'rightOpen', left ? _leftOpen : _rightOpen);
  }

  @override
  Widget build(BuildContext context) {
    _maybeTours();
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 900;
    final s = app.state;
    // A file opened on a narrow screen shows in the right drawer
    if ((app.previewPath != null || app.previewDiff != null) && _rightTab != 'preview') _rightTab = 'preview';
    // A newly opened diff shows the right-hand pane if it was hidden (once: it can be hidden again)
    final diffPath = app.previewDiff?['path'] as String?;
    if (diffPath != _lastDiff) {
      _lastDiff = diffPath;
      if (diffPath != null && !_rightOpen) _rightOpen = true;
    }

    final left = _LeftPane(
      app: app,
      explorerKey: _explorerKey,
      sessionsOpen: _sessionsOpen,
      onToggleSessions: () => setState(() => _sessionsOpen = !_sessionsOpen),
      onPicked: narrow ? () => Navigator.of(context).maybePop() : null,
    );
    final right = _RightPane(app: app, tab: _rightTab, onTab: (t) => setState(() => _rightTab = t));

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () => _toggle(true, narrow),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () => _toggle(true, narrow),
        const SingleActivator(LogicalKeyboardKey.keyJ, meta: true): () => _toggle(false, narrow),
        const SingleActivator(LogicalKeyboardKey.keyJ, control: true): () => _toggle(false, narrow),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () => sessionPicker(context, app),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => sessionPicker(context, app),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          key: _scaffold,
          drawer: narrow ? Drawer(width: 320, child: SafeArea(child: left)) : null,
          endDrawer: narrow ? Drawer(width: 420, child: SafeArea(child: right)) : null,
          body: SafeArea(
            child: Column(
              children: [
                _TopBar(app: app, narrow: narrow, onLeft: () => _toggle(true, narrow), onRight: () => _toggle(false, narrow)),
                Expanded(
                  child: Row(
                    children: [
                      if (!narrow && _leftOpen) ...[
                        SizedBox(width: _leftW, child: left),
                        _Resizer(
                          onDrag: (d) => setState(() => _leftW = (_leftW + d).clamp(200, 480)),
                          onEnd: () => app.prefs.setDouble('leftW', _leftW),
                        ),
                      ],
                      Expanded(child: s == null ? const SizedBox.shrink() : _Center(app: app)),
                      if (!narrow && _rightOpen) ...[
                        _Resizer(
                          onDrag: (d) => setState(() => _rightW = (_rightW - d).clamp(280, 900)),
                          onEnd: () => app.prefs.setDouble('rightW', _rightW),
                        ),
                        SizedBox(width: _rightW, child: right),
                      ],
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

class _Resizer extends StatefulWidget {
  const _Resizer({required this.onDrag, required this.onEnd});
  final ValueChanged<double> onDrag;
  final VoidCallback onEnd;
  @override
  State<_Resizer> createState() => _ResizerState();
}

/// The panel edge: a hairline that turns gold under the pointer and while dragged.
class _ResizerState extends State<_Resizer> {
  bool _hot = false, _drag = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeColumn,
    onEnter: (_) => setState(() => _hot = true),
    onExit: (_) => setState(() => _hot = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => setState(() => _drag = true),
      onHorizontalDragUpdate: (d) => widget.onDrag(d.delta.dx),
      onHorizontalDragEnd: (_) {
        setState(() => _drag = false);
        widget.onEnd();
      },
      child: SizedBox(
        width: 5,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: _hot || _drag ? 2 : 0.8,
            color: _hot || _drag ? AppColors.accent(context) : Theme.of(context).dividerColor,
          ),
        ),
      ),
    ),
  );
}

// --- Top bar ---

class _TopBar extends StatelessWidget {
  const _TopBar({required this.app, required this.narrow, required this.onLeft, required this.onRight});
  final AppController app;
  final bool narrow;
  final VoidCallback onLeft, onRight;

  @override
  Widget build(BuildContext context) {
    final s = app.state;
    final theme = Theme.of(context);
    final wsColor = switch (app.wsStatus) {
      WsStatus.live => Palette.green,
      _ => Palette.yellow,
    };
    final online = s?.slots.where((x) => x.online).length ?? 0;
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        border: Border(bottom: BorderSide(color: AppColors.accent(context).withValues(alpha: 0.45), width: 0.8)),
      ),
      child: Row(
        children: [
          // The same glyph as the right toggle, mirrored: one panel on each side
          IconButton(tooltip: '${tr('Sessions and files')} (${shortcutLabel('B')})', icon: Transform.flip(flipX: true, child: const Icon(Icons.view_sidebar_outlined, size: 18)), onPressed: onLeft),
          Image.asset('assets/logo.png', width: 24, height: 24, filterQuality: FilterQuality.medium),
          const SizedBox(width: 8),
          if (!narrow) Text(tr('Synetheon'), style: AppFonts.title.copyWith(fontSize: 17, letterSpacing: 2, color: theme.colorScheme.onSurface)),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => sessionPicker(context, app),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Dot(wsColor),
                    const SizedBox(width: 6),
                    Flexible(child: Text(s?.session?.name ?? tr('No session selected'), overflow: TextOverflow.ellipsis)),
                    const Icon(Icons.expand_more_rounded, size: 18),
                  ],
                ),
              ),
            ),
          ),
          if (!narrow && s?.session != null) ...[
            Text(tr('{n} online', {'n': online}), style: TextStyle(fontSize: 12, color: theme.hintColor)),
            const SizedBox(width: 12),
          ],
          if (!narrow) KeyedSubtree(key: TourKeys.planMeter, child: PlanMeter(app: app)),
          const SizedBox(width: 6),
          Tooltip(
            message: tr('Broker status'),
            child: HoverInk(
              borderRadius: BorderRadius.circular(12),
              onTap: () => brokerDialog(context, app),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    Dot(s?.brokerAlive == true ? Palette.green : Palette.red),
                    const SizedBox(width: 5),
                    if (!narrow) Text('Broker', style: TextStyle(fontSize: 12, color: theme.hintColor)),
                  ],
                ),
              ),
            ),
          ),
          if (!narrow)
            Text(app.wsStatus == WsStatus.live ? tr('live') : tr('reconnecting…'), style: TextStyle(fontSize: 12, color: wsColor)),
          if (app.backend.supported && app.mode == ConnMode.local)
            IconButton(
              tooltip: tr('Backend log'),
              icon: const Icon(Icons.terminal_outlined, size: 18),
              onPressed: () => backendLogDialog(context, app),
            ),
          IconButton(
            key: TourKeys.settings,

            tooltip: tr('Settings'),
            icon: const Icon(Icons.settings_outlined, size: 18),
            onPressed: () => appSettingsDialog(context, app),
          ),
          IconButton(tooltip: tr('Toggle preview ({key})', {'key': shortcutLabel('J')}), icon: const Icon(Icons.view_sidebar_outlined, size: 18), onPressed: onRight),
        ],
      ),
    );
  }
}

// --- Left: sessions + explorer ---

class _LeftPane extends StatelessWidget {
  const _LeftPane({
    required this.app,
    required this.explorerKey,
    required this.sessionsOpen,
    required this.onToggleSessions,
    this.onPicked,
  });
  final AppController app;
  final GlobalKey<ExplorerState> explorerKey;
  final bool sessionsOpen;
  final VoidCallback onToggleSessions;
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context) {
    final s = app.state;
    final theme = Theme.of(context);
    final root = s?.session?.projectDir;
    Widget header(String title, bool open, VoidCallback onTap, List<Widget> actions) => Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: HoverInk(
              onTap: onTap,
              child: Row(
                children: [
                  Icon(open ? Icons.expand_more_rounded : Icons.chevron_right_rounded, size: 16, color: theme.hintColor),
                  Flexible(
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: theme.hintColor),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
    return Container(
      key: TourKeys.sidebar,
      color: theme.colorScheme.surfaceContainerLowest,
      child: Column(
        children: [
          header(tr('Sessions').toUpperCase(), sessionsOpen, onToggleSessions, [
            IconButton(
              tooltip: tr('New team'),
              icon: const Icon(Icons.add_rounded, size: 18),
              onPressed: s == null ? null : () => newTeamDialog(context, app),
            ),
            IconButton(
              tooltip: tr('New empty session'),
              icon: const Icon(Icons.create_new_folder_outlined, size: 17),
              onPressed: s == null ? null : () => newSessionDialog(context, app),
            ),
          ]),
          if (sessionsOpen)
            Flexible(
              flex: 2,
              child: s == null ? const SizedBox.shrink() : _SessionList(app: app, onPicked: onPicked),
            ),
          const Divider(height: 1),
          header('${tr('Explorer').toUpperCase()}  ${root != null ? baseName(root) : ''}', true, () {}, [
            IconButton(
              tooltip: tr('Refresh'),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              onPressed: () => explorerKey.currentState?.refresh(),
            ),
            IconButton(
              tooltip: tr('Collapse folders'),
              icon: const Icon(Icons.unfold_less_rounded, size: 16),
              onPressed: () => explorerKey.currentState?.collapseAll(),
            ),
          ]),
          Expanded(
            flex: 3,
            child: Explorer(key: explorerKey, app: app),
          ),
        ],
      ),
    );
  }
}

List<Session> sortedSessions(List<Session> list) {
  const order = {'active': 0, 'paused': 1, 'archived': 2};
  return [...list]..sort((a, b) {
    final so = (order[a.status] ?? 3) - (order[b.status] ?? 3);
    return so != 0 ? so : b.lastActiveAt - a.lastActiveAt;
  });
}

Color sessionDot(String status) => status == 'active'
    ? Palette.green
    : status == 'paused'
    ? Palette.yellow
    : Palette.grey;

class _SessionList extends StatelessWidget {
  const _SessionList({required this.app, this.onPicked});
  final AppController app;
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final theme = Theme.of(context);
    final sessions = sortedSessions(s.sessions);
    if (sessions.isEmpty) {
      return EmptyNote(s.brokerAlive ? tr('No sessions yet — use + to start a team.') : tr('Broker is not running.'));
    }
    final rows = <Widget>[];
    String? last;
    for (final x in sessions) {
      if (x.status != last) {
        last = x.status;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 2),
            child: Text(tr(x.status), style: TextStyle(fontSize: 11, color: theme.hintColor)),
          ),
        );
      }
      final current = x.id == s.sessionId;
      rows.add(
        Tooltip(
          message: '${x.id}\n${x.projectDir}',
          waitDuration: const Duration(milliseconds: 600),
          child: HoverInk(
            onTap: () {
              app.selectSession(x.id);
              onPicked?.call();
            },
            child: Container(
              color: current ? theme.colorScheme.primary.withValues(alpha: 0.12) : null,
              padding: const EdgeInsets.only(left: 14, right: 2),
              child: Row(
                children: [
                  Dot(sessionDot(x.status)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      x.name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: current ? FontWeight.w600 : null),
                    ),
                  ),
                  Text(timeSince(x.lastActiveAt), style: TextStyle(fontSize: 11, color: theme.hintColor)),
                  GlassDropdownButton<VoidCallback>(
                    tooltip: tr('Session actions'),
                    icon: const Icon(Icons.more_horiz_rounded, size: 16),
                    padding: const EdgeInsets.all(6),
                    onSelected: (f) => f(),
                    items: sessionMenuItems(context, app, x),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return ListView(padding: EdgeInsets.zero, children: rows);
  }
}

List<GlassDropdownItem<VoidCallback>> sessionMenuItems(BuildContext context, AppController app, Session x) {
  final sid = x.id;
  final archived = x.status == 'archived';
  GlassDropdownItem<VoidCallback> item(String label, VoidCallback f, {bool enabled = true, bool danger = false, bool divider = false}) =>
      GlassDropdownItem<VoidCallback>(
        value: f,
        label: tr(label),
        enabled: enabled,
        dividerBefore: divider,
        textColor: danger ? AppColors.danger : null,
      );
  return [
    item('Open', () => app.selectSession(sid), enabled: sid != app.state?.sessionId),
    item('Pause', () async {
      if (await confirmDialog(
        context,
        title: tr('Pause "{name}"?', {'name': x.name}),
        sid: sid,
        message: tr('Pauses every connected agent of this session.'),
        confirmLabel: 'Pause all',
      )) {
        await app.run('Pause', () => app.post('session/control', {'session_id': sid, 'action': 'pause'}));
      }
    }, enabled: x.status == 'active'),
    item(
      'Resume',
      () => app.run('Resume', () => app.post('session/control', {'session_id': sid, 'action': 'resume'})),
      enabled: x.status == 'paused',
    ),
    item('Relaunch disconnected agents', () async {
      if (await confirmDialog(
        context,
        title: tr('Relaunch agents of "{name}"?', {'name': x.name}),
        sid: sid,
        message: tr(
          'Respawns every disconnected, unreleased agent with a handoff of its role, plan items and recent messages. They run under this dashboard. Agents another orchestrator still runs are not touched.',
        ),
        confirmLabel: 'Relaunch',
      )) {
        await app.run('Relaunch', () => app.post('session/relaunch', {'session_id': sid}));
      }
    }),
    item('Export JSON', () => launchUrl(app.api!.url('/api/session/export', {'session_id': sid}), mode: LaunchMode.externalApplication), divider: true),
    item('Check references…', () => checkReferencesDialog(context, app)),
    item('Model providers…', () => providersDialog(context, app)),
    item('Agent CLIs…', () => clisDialog(context, app)),
    item('Archive', () async {
      if (await confirmDialog(
        context,
        title: tr('Archive "{name}"?', {'name': x.name}),
        sid: sid,
        message: tr(
          'Marks the session archived (like <span class="mono">multiagents session archive</span>). Running agents are not stopped — use <b>End session</b> for that.',
        ).replaceAll(RegExp(r'<[^>]+>'), ''),
        confirmLabel: 'Archive',
      )) {
        await app.run('Archive', () => app.post('session/archive', {'session_id': sid}));
      }
    }, enabled: !archived),
    item(
      'End session',
      () async {
        if (await confirmDialog(
          context,
          title: tr('End "{name}"?', {'name': x.name}),
          sid: sid,
          message: tr('Stops the agents this dashboard runs, marks every agent disconnected and archives the session.'),
          confirmLabel: 'End session',
          danger: true,
        )) {
          await app.run('End session', () => app.post('session/end', {'session_id': sid}));
        }
      },
      enabled: !archived,
      danger: true,
    ),
    item('Delete…', () async {
      if (await confirmDialog(
        context,
        title: tr('Delete "{name}" permanently?', {'name': x.name}),
        sid: sid,
        message: tr(
          'Stops its agents and deletes all slots, messages, plans and locks. <b>This cannot be undone.</b> Export first if you want a copy. Project files are not touched.',
        ).replaceAll(RegExp(r'<[^>]+>'), ''),
        confirmLabel: 'Delete forever',
        danger: true,
        typeToConfirm: sid,
      )) {
        await app.run('Delete', () => app.post('session/delete', {'session_id': sid, 'confirm': sid}));
      }
    }, danger: true),
  ];
}

Future<void> sessionPicker(BuildContext context, AppController app) async {
  final s = app.state;
  if (s == null) return;
  final q = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final needle = q.text.toLowerCase();
        final list = sortedSessions(s.sessions)
            .where(
              (x) =>
                  needle.isEmpty ||
                  x.name.toLowerCase().contains(needle) ||
                  x.id.contains(needle) ||
                  x.projectDir.toLowerCase().contains(needle),
            )
            .toList();
        void pick(Session x) {
          app.selectSession(x.id);
          Navigator.pop(ctx);
        }

        return Dialog(
          alignment: const Alignment(0, -0.6),
          child: SizedBox(
            width: 560,
            height: 440,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: q,
                    autofocus: true,
                    decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded, size: 18), hintText: tr('Search sessions...')),
                    onChanged: (_) => set(() {}),
                    onSubmitted: (_) => list.isNotEmpty ? pick(list.first) : null,
                  ),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final x in list)
                        Material(type: MaterialType.transparency, child: ListTile(hoverColor: AppColors.accent(context).withValues(alpha: 0.10), 
                          dense: true,
                          selected: x.id == s.sessionId,
                          leading: Dot(sessionDot(x.status)),
                          title: Text(x.name),
                          subtitle: Text(x.projectDir, overflow: TextOverflow.ellipsis),
                          trailing: Text(timeSince(x.lastActiveAt), style: const TextStyle(fontSize: 11)),
                          onTap: () => pick(x),
                        )),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

// --- Right: preview + team ---

class _RightPane extends StatelessWidget {
  const _RightPane({required this.app, required this.tab, required this.onTab});
  final AppController app;
  final String tab;
  final ValueChanged<String> onTab;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final team = app.state?.liveSlots.length ?? 0;
    Widget t(String id, String label) => HoverInk(
      onTap: () => onTab(id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: tab == id ? AppColors.accent(context) : Colors.transparent, width: 2)),
        ),
        child: Text(label, style: TextStyle(fontSize: 13, fontWeight: tab == id ? FontWeight.w600 : null)),
      ),
    );
    return Container(
      key: TourKeys.preview,
      color: theme.colorScheme.surfaceContainerLowest,
      child: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: Row(children: [t('preview', tr('Preview')), t('team', '${tr('Team')}  $team')]),
          ),
          Expanded(
            child: tab == 'preview' ? PreviewPane(app: app) : TeamRoster(app: app),
          ),
        ],
      ),
    );
  }
}

// --- Center: session bar, banners, tabs ---

/// No session selected: the name, a line on what the app is for, and the way in.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    final ink = theme.colorScheme.onSurface;
    Widget rule() => Container(width: 44, height: 0.8, color: gold);
    return Container(
      color: theme.colorScheme.surface,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: gold.withValues(alpha: 0.6), width: 0.8),
              ),
              child: Image.asset('assets/logo.png', width: 52, height: 52, filterQuality: FilterQuality.medium),
            ),
            const SizedBox(height: 22),
            Text(tr('Synetheon'), style: AppFonts.title.copyWith(fontSize: 30, letterSpacing: 6, color: ink)),
            const SizedBox(height: 4),
            Text('SYNETHEON', style: TextStyle(fontSize: 11, letterSpacing: 5, color: gold, fontWeight: FontWeight.w600)),
            const SizedBox(height: 18),
            Row(mainAxisSize: MainAxisSize.min, children: [rule(), const SizedBox(width: 10), Icon(Icons.diamond_outlined, size: 10, color: gold), const SizedBox(width: 10), rule()]),
            const SizedBox(height: 18),
            Text(
              tr('Different AIs as one team: they plan, divide the work, check each other and stop for your decisions.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.hintColor, height: 1.7, letterSpacing: 0.4),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              key: TourKeys.newTeam,
              onPressed: () => newTeamDialog(context, app),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(tr('New Team')),
            ),
            const SizedBox(height: 12),
            Text(tr('Or pick a session on the left.'), style: TextStyle(fontSize: 12.5, color: theme.hintColor, letterSpacing: 0.3)),
          ],
        ),
      ),
    );
  }
}

class _Center extends StatelessWidget {
  const _Center({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    if (s.session == null) {
      if (!s.brokerAlive) return EmptyNote(tr('Broker is not running.'));
      return _Welcome(app: app);
    }
    final warnings = s.guardrails.where((g) => g.usageStatus == 'warning' || g.usageStatus == 'triggered').length;
    final badges = {
      'chat': '${s.messages.where((m) => !m.isSystem).length}',
      'activity': s.approvals.isNotEmpty ? '${s.approvals.length}!' : '',
      'changes': app.changesCount > 0 ? '${app.changesCount}' : '',
      'terminal': app.terminals.isNotEmpty ? '${app.terminals.length}' : '',
      'agents': '${s.slots.where((x) => x.online).length}',
      'plan': s.plan?.meta != null ? '${s.plan!.completion}%' : '-',
      'reviews': s.reviews.any((r) => r.status == 'disputed')
          ? '${s.reviews.where((r) => r.status == 'disputed').length}!'
          : s.reviews.isNotEmpty
          ? '${s.reviews.length}'
          : '',
      'knowledge': '${s.knowledge.length}',
      'files': '${s.fileLocks.length + s.fileOwnership.length}',
      'stats': warnings > 0 ? '$warnings!' : '',
    };
    const labels = {
      'chat': 'Chat',
      'activity': 'Activity',
      'changes': 'Changes',
      'terminal': 'Terminal',
      'agents': 'Agents',
      'plan': 'Plan',
      'reviews': 'Reviews',
      'knowledge': 'Knowledge',
      'files': 'Locks',
      'stats': 'Usage',
    };
    final theme = Theme.of(context);
    final panel = switch (app.activeTab) {
      'activity' => ActivityPanel(app: app),
      'changes' => ChangesPanel(app: app),
      'terminal' => TerminalPanel(app: app),
      'agents' => AgentsPanel(app: app),
      'plan' => PlanPanel(app: app),
      'reviews' => ReviewsPanel(app: app),
      'knowledge' => KnowledgePanel(app: app),
      'files' => LocksPanel(app: app),
      'stats' => UsagePanel(app: app),
      _ => ChatPanel(app: app),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyedSubtree(key: TourKeys.sessionBar, child: _SessionBar(app: app)),
        ..._banners(context, app),
        Container(
          key: TourKeys.tabs,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in visibleTabs)
                  HoverInk(
                    onTap: () => app.setTab(t),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: app.activeTab == t ? AppColors.accent(context) : Colors.transparent, width: 2),
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(tr(labels[t]), style: TextStyle(fontSize: 13, fontWeight: app.activeTab == t ? FontWeight.w600 : null)),
                          if (badges[t]!.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: badges[t]!.endsWith('!')
                                    ? Palette.yellow.withValues(alpha: 0.25)
                                    : theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(badges[t]!, style: const TextStyle(fontSize: 11)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Expanded(child: panel),
      ],
    );
  }
}

String _sessionBadge(DashboardState s, Session x) {
  if (x.status == 'archived') return 'archived';
  if (s.awaitingHuman) return 'waiting for you';
  if (x.status == 'paused') return 'paused';
  if (s.sessionComplete) return 'completed';
  return 'active';
}

class _SessionBar extends StatelessWidget {
  const _SessionBar({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) => _build(context, c.maxWidth));

  Widget _build(BuildContext context, double width) {
    final s = app.state!;
    final x = s.session!;
    final theme = Theme.of(context);
    final sid = x.id;
    final archived = x.status == 'archived', paused = x.status == 'paused';
    final badge = _sessionBadge(s, x);
    final badgeColor = switch (badge) {
      'archived' => Palette.grey,
      'waiting for you' => Palette.purple,
      'paused' => Palette.yellow,
      'completed' => Palette.green,
      _ => Palette.green,
    };
    final approved = s.slots.where((y) => y.taskState == 'approved').length;
    final releasable = s.slots.where((y) => !y.released && y.taskState != 'idle').length;
    // Icon-only actions unless the center pane has room for labels next to the title
    final compact = width < 1050;

    Widget btn(String label, IconData icon, VoidCallback? onPressed, {Color? color, bool primary = false}) {
      if (compact)
        return IconButton(
          tooltip: tr(label),
          icon: Icon(icon, size: 18, color: onPressed == null ? null : color),
          onPressed: onPressed,
        );
      final child = Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 15), const SizedBox(width: 5), Text(tr(label))]);
      return Padding(
        padding: const EdgeInsets.only(left: 6),
        child: primary
            ? FilledButton(onPressed: onPressed, child: child)
            : OutlinedButton(
                style: AppButtons.outlinedColored(color),
                onPressed: onPressed,
                child: child,
              ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The name on its own line; the status badges always one row under it
                Text(
                  x.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.title.copyWith(fontSize: 18, color: Theme.of(context).colorScheme.onSurface),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 8,
                    children: [
                    Badge2(tr(badge), color: badgeColor),
                    Badge2(
                      tr(s.humanGate ? 'human gate on' : 'human gate off'),
                      color: s.humanGate ? Palette.purple : Palette.grey,
                      tooltip: tr('Human gate: when on, approved work waits for your release instead of auto-ending'),
                      onTap: () =>
                          app.run('Human gate', () => app.post('session/human-gate', {'session_id': sid, 'enabled': !s.humanGate})),
                    ),
                    Badge2(
                      tr(s.confine ? 'project sandbox on' : 'project sandbox off'),
                      color: s.confine ? Palette.green : Palette.red,
                      tooltip: tr(
                        'Project sandbox: agents work only inside the project folder; reading or writing outside it needs your approval. Click to switch.',
                      ),
                      onTap: () async {
                        if (s.confine &&
                            !await confirmDialog(
                              context,
                              title: tr('Turn the project sandbox off?'),
                              sid: sid,
                              message: tr(
                                'Agents may then read and write anywhere your user account can, without asking. Shell commands of running Claude and Gemini agents stay sandboxed until they restart.',
                              ),
                              confirmLabel: 'Turn off',
                              danger: true,
                            )) {
                          return;
                        }
                        await app.run('Project sandbox', () => app.post('session/confine', {'session_id': sid, 'enabled': !s.confine}));
                      },
                    ),
                  ],
                  ),
                ),
                const SizedBox(height: 2),
                Tooltip(
                  message: '${x.id} · ${x.projectDir}',
                  child: Text(
                    '${x.projectDir}${s.managed ? tr(' · agents run under this dashboard') : ''}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: theme.hintColor),
                  ),
                ),
              ],
            ),
          ),
          btn(
            'Pause',
            Icons.pause_rounded,
            archived || paused
                ? null
                : () async {
                    if (await confirmDialog(
                      context,
                      title: tr('Pause the whole session?'),
                      sid: sid,
                      message: tr(
                        'Every connected agent gets a pause signal, its incoming messages are held and its file locks are released. Resume picks up where they stopped.',
                      ),
                      confirmLabel: 'Pause all',
                    )) {
                      await app.run('Pause', () => app.post('session/control', {'session_id': sid, 'action': 'pause'}));
                    }
                  },
            color: Palette.yellow,
          ),
          btn(
            'Resume',
            Icons.play_arrow_rounded,
            archived || !paused
                ? null
                : () => app.run('Resume', () => app.post('session/control', {'session_id': sid, 'action': 'resume'})),
            color: Palette.green,
          ),
          btn(
            s.qaMode ? 'End Q&A' : 'Q&A mode',
            s.qaMode ? Icons.play_circle_outline_rounded : Icons.back_hand_outlined,
            () => toggleQa(context, app),
            primary: s.qaMode,
          ),
          btn('Add Agent', Icons.person_add_outlined, archived ? null : () => addAgentDialog(context, app, sid)),
          GlassDropdownButton<VoidCallback>(
            tooltip: tr('Release'),
            onSelected: (f) => f(),
            items: [
              GlassDropdownItem(
                value: () => gateRelease(context, app, sid, true),
                enabled: approved > 0,
                label: '${tr('Release all approved')}  ($approved)',
              ),
              GlassDropdownItem(
                value: () => gateRelease(context, app, sid, false),
                enabled: releasable > 0,
                label: '${tr('Release all')}  ($releasable)',
                textColor: AppColors.danger,
              ),
            ],
            customButton: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.outbox_outlined, size: 16),
                  if (!compact) ...[const SizedBox(width: 4), Text(tr('Release'))],
                  const Icon(Icons.expand_more_rounded, size: 16),
                ],
              ),
            ),
          ),
          GlassDropdownButton<VoidCallback>(
            tooltip: tr('More'),
            icon: const Icon(Icons.more_horiz_rounded, size: 18),
            onSelected: (f) => f(),
            items: sessionMenuItems(context, app, x),
          ),
        ],
      ),
    );
  }
}

Future<void> toggleQa(BuildContext context, AppController app) async {
  final sid = app.requireSid();
  if (sid == null) return;
  if (app.state!.qaMode) {
    await app.run('Q&A mode', () => app.post('session/qa', {'session_id': sid, 'enabled': false}));
    return;
  }
  if (await confirmDialog(
    context,
    title: tr("Put the team's work on hold?"),
    sid: sid,
    message: tr(
      "Every agent stops its current turn and waits. Then ask one agent at a time (pick it under <b>To</b>); it answers you in the chat and may read files, but not edit or run commands. Teammates' messages wait until you end Q&A, and then everyone resumes.",
    ).replaceAll(RegExp(r'<[^>]+>'), ''),
    confirmLabel: 'Start Q&A',
  )) {
    await app.run('Q&A mode', () => app.post('session/qa', {'session_id': sid, 'enabled': true}));
  }
}

List<Widget> _banners(BuildContext context, AppController app) {
  final s = app.state!;
  final sid = s.sessionId!;
  Widget banner({required Color color, required String title, required String text, List<Widget> actions = const [], VoidCallback? onTap}) {
    final w = Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (text.isNotEmpty) Text(text, style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
              ],
            ),
          ),
          for (final a in actions) Padding(padding: const EdgeInsets.only(left: 8), child: a),
        ],
      ),
    );
    return onTap == null ? w : HoverInk(onTap: onTap, child: w);
  }

  return [
    if (s.awaitingHuman)
      banner(
        color: Palette.purple,
        title: '⚠ ${tr('Waiting for your approval')}',
        text: tr('Every agent is approved. Review the work, then release it or send it back.'),
        actions: [
          OutlinedButton(
            style: AppButtons.outlinedColored(Palette.red),
            onPressed: () => sendBackDialog(context, app, sid, null),
            child: Text(tr('Send back for revision')),
          ),
          FilledButton(onPressed: () => gateRelease(context, app, sid, true), child: Text(tr('Approve & Release'))),
        ],
      ),
    if (s.qaMode)
      banner(
        color: Palette.blue,
        title: '✋ ${tr('Q&A mode — work is on hold')}',
        text: tr(
          "Agents stopped their tasks and only answer you. Pick an agent under To and ask; teammates' messages wait until you end Q&A.",
        ),
        actions: [FilledButton(onPressed: () => toggleQa(context, app), child: Text(tr('End Q&A, resume work')))],
      ),
    if (s.brokerMissing.isNotEmpty)
      banner(
        color: Palette.yellow,
        title: '⚠ ${tr('The broker runs older code')}',
        text: tr(
          'It was started before an update, so replies to you, Q&A mode and the live thinking view do not work yet. Restarting it keeps sessions, messages and running agents.',
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              if (await confirmDialog(
                context,
                title: tr('Restart the broker?'),
                message: tr(
                  'Sessions, messages and plans are stored on disk and stay. Running agents keep running; for a few seconds their requests to the broker fail and are retried.',
                ),
                confirmLabel: 'Restart broker',
              )) {
                await app.run('Restart broker', () => app.post('broker/restart', {}));
              }
            },
            child: Text(tr('Restart broker')),
          ),
        ],
      ),
    if (s.approvals.isNotEmpty && app.activeTab != 'activity')
      banner(
        color: Palette.yellow,
        title:
            '✋ ${tr(s.approvals.length == 1 ? '{n} step waiting for your approval' : '{n} steps waiting for your approval', {'n': s.approvals.length})}',
        text: s.approvals.take(3).map((a) => '${s.slotById(a.slotId)?.name ?? '?'}: ${a.title}').join(' · '),
        actions: [FilledButton(onPressed: () => app.setTab('activity'), child: Text(tr('Review')))],
        onTap: () => app.setTab('activity'),
      ),
  ];
}

/// Shown until the first state arrives: starting the backend, or a connection problem.
class ConnectScreen extends StatelessWidget {
  const ConnectScreen({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = app.backend;
    final local = app.mode == ConnMode.local && b.supported;
    final failed = app.connectFailed || b.status == BackendStatus.failed;
    final status = !local
        ? (failed ? tr('Cannot reach the server') : tr('Connect'))
        : switch (b.status) {
            BackendStatus.starting => tr('Starting local backend…'),
            BackendStatus.failed => tr(b.error),
            BackendStatus.external => tr('Using the dashboard server already running on this port'),
            BackendStatus.running => tr('Local backend running'),
            _ => tr('Local backend stopped'),
          };
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/logo.png', width: 72, height: 72, filterQuality: FilterQuality.medium),
                const SizedBox(height: 16),
                Text('Synetheon · 智谕', style: AppFonts.title.copyWith(fontSize: 26, letterSpacing: 3, color: theme.colorScheme.onSurface)),
                const SizedBox(height: 10),
                Container(width: 56, height: 1, color: AppColors.accent(context)),
                const SizedBox(height: 6),
                Text(
                  app.serverUrl,
                  style: TextStyle(color: theme.hintColor, fontFamily: 'Menlo', fontSize: 12.5),
                ),
                const SizedBox(height: 24),
                if (!failed) const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5)),
                const SizedBox(height: 14),
                Text(
                  status,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: failed ? theme.colorScheme.error : null),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    if (failed) FilledButton(onPressed: app.connect, child: Text(tr('Retry'))),
                    OutlinedButton(onPressed: () => appSettingsDialog(context, app), child: Text(tr('Settings'))),
                    if (local) OutlinedButton(onPressed: () => backendLogDialog(context, app), child: Text(tr('Backend log'))),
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
