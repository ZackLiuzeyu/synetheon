import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'dialogs.dart';
import 'tour.dart';
import 'widgets.dart';

const _stepIcon = {'thinking': '💭', 'tool_call': '🔧', 'command': '〉', 'file_change': '✎', 'approval': '✋', 'status': '•', 'error': '⚠'};
const _toolIcon = {
  'Read': '👁',
  'Write': '📝',
  'Edit': '✎',
  'MultiEdit': '✎',
  'Bash': '〉',
  'shell': '〉',
  'Grep': '🔍',
  'Glob': '🔍',
  'WebFetch': '🌐',
  'WebSearch': '🌐',
  'Task': '🤖',
  'Agent': '🤖',
  'TodoWrite': '☑',
};

class DiffLine {
  DiffLine(this.kind, this.text);
  final String kind; // add | del | ctx | hunk
  final String text;
}

List<DiffLine> lineDiff(String? oldText, String? newText) {
  final a = (oldText ?? '').split('\n'), b = (newText ?? '').split('\n');
  var pre = 0;
  while (pre < a.length && pre < b.length && a[pre] == b[pre]) {
    pre++;
  }
  var suf = 0;
  while (suf < a.length - pre && suf < b.length - pre && a[a.length - 1 - suf] == b[b.length - 1 - suf]) {
    suf++;
  }
  return [
    for (final l in a.sublist((pre - 2).clamp(0, pre), pre)) DiffLine('ctx', ' $l'),
    for (final l in a.sublist(pre, a.length - suf)) DiffLine('del', '-$l'),
    for (final l in b.sublist(pre, b.length - suf)) DiffLine('add', '+$l'),
    for (final l in a.sublist(a.length - suf, (a.length - suf + 2).clamp(0, a.length))) DiffLine('ctx', ' $l'),
  ];
}

List<DiffLine> unifiedDiff(String diff) => [
  for (final l in diff.split('\n'))
    DiffLine(
      l.startsWith('@@')
          ? 'hunk'
          : l.startsWith('+') && !l.startsWith('+++')
          ? 'add'
          : l.startsWith('-') && !l.startsWith('---')
          ? 'del'
          : 'ctx',
      l,
    ),
];

class DiffView extends StatelessWidget {
  const DiffView(this.lines, {super.key, this.maxLines = 400});
  final List<DiffLine> lines;
  final int maxLines;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Color? bg(String k) => switch (k) {
      'add' => Palette.green.withValues(alpha: dark ? 0.25 : 0.12),
      'del' => Palette.red.withValues(alpha: dark ? 0.25 : 0.12),
      'hunk' => Palette.blue.withValues(alpha: 0.1),
      _ => null,
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 4),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(6)),
      clipBehavior: Clip.antiAlias,
      // Rows span the full width (or the longest line, scrolling sideways)
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: c.maxWidth),
            child: IntrinsicWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final l in lines.take(maxLines))
                    Container(
                      color: bg(l.kind),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        l.text,
                        style: const TextStyle(fontFamily: 'Menlo', fontFamilyFallback: ['monospace'], fontSize: 12, height: 1.4),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _fileLine(AppController app, String path, [String prefix = '']) => Padding(
  padding: const EdgeInsets.only(top: 4),
  child: RichMd('$prefix$path', app: app, fontSize: 12.5),
);

Widget editDiff(AppController app, Json input) {
  final edits = input['edits'] is List
      ? [
          for (final e in input['edits'] as List)
            if (e is Map) e,
        ]
      : [
          {'old_string': input['old_string'], 'new_string': input['new_string']},
        ];
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _fileLine(app, '${input['file_path'] ?? ''}'),
      for (final e in edits) DiffView(lineDiff(e['old_string'] as String?, e['new_string'] as String?)),
    ],
  );
}

Widget changesDiff(AppController app, List changes) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final c in changes)
      if (c is Map) ...[
        _fileLine(app, '${c['path'] ?? ''}', '${tr('${c['kind'] ?? 'update'}')} '),
        if (c['diff'] is String) DiffView(unifiedDiff(c['diff'] as String)),
      ],
  ],
);

Widget writeDiff(AppController app, Json input, int max) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    _fileLine(app, '${input['file_path'] ?? ''}'),
    DiffView([for (final l in '${input['content'] ?? ''}'.split('\n').take(max)) DiffLine('add', '+$l')]),
  ],
);

Widget toolInput(AppController app, String? tool, Json input, {bool approval = false}) {
  if (tool == 'Edit' || tool == 'MultiEdit') return editDiff(app, input);
  if (tool == 'Write') return writeDiff(app, input, approval ? 60 : 200);
  if (tool == 'Bash' || tool == 'shell') {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Mono('${input['command'] ?? ''}'),
        if (input['description'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('${input['description']}', style: const TextStyle(fontSize: 12)),
          ),
      ],
    );
  }
  if (tool == 'apply_patch' && input['changes'] is List) return changesDiff(app, input['changes'] as List);
  if (tool == 'Read' && !approval) {
    return _fileLine(app, '${input['file_path'] ?? ''}', '');
  }
  if (input.isEmpty) return const SizedBox.shrink();
  return Mono(const JsonEncoder.withIndent('  ').convert(input));
}

Widget outputBlock(BuildContext context, String label, String text, bool isErr) => Padding(
  padding: const EdgeInsets.only(top: 8),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        tr(label),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isErr ? Palette.red : Theme.of(context).hintColor),
      ),
      const SizedBox(height: 2),
      Mono(text.length > 20000 ? '${text.substring(0, 20000)}\n…' : text, color: isErr ? Palette.red : null),
    ],
  ),
);

class ApprovalCards extends StatelessWidget {
  const ApprovalCards({super.key, required this.app});
  final AppController app;
  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    return Column(
      children: [for (final a in s.approvals) _ApprovalCard(key: ValueKey(a.id), app: app, a: a)],
    );
  }
}

class _ApprovalCard extends StatefulWidget {
  const _ApprovalCard({super.key, required this.app, required this.a});
  final AppController app;
  final Approval a;
  @override
  State<_ApprovalCard> createState() => _ApprovalCardState();
}

class _ApprovalCardState extends State<_ApprovalCard> {
  final _note = TextEditingController();
  bool _busy = false;

  Future<void> _decide(String d) async {
    final sid = widget.app.requireSid();
    if (sid == null) return;
    setState(() => _busy = true);
    await widget.app.run(
      'Approval',
      () => widget.app.post('approvals/decide', {
        'session_id': sid,
        'approval_id': widget.a.id,
        'decision': d == 'deny' ? 'deny' : 'allow',
        'always': d == 'always',
        'note': _note.text.trim(),
      }),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app, a = widget.a;
    final slot = app.state!.slotById(a.slotId);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Palette.yellow.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Palette.yellow.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              slot != null ? Avatar.slot(slot, size: 28) : Avatar(name: '?', color: Palette.slot(a.slotId), size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('<b>{name}</b> wants to run <code>{tool}</code>', {
                        'name': slot?.name ?? '?',
                        'tool': a.tool,
                      }).replaceAll(RegExp(r'<[^>]+>'), ''),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text('${a.title} · ${timeSince(a.createdAt)}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          toolInput(app, a.tool, a.input, approval: true),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 320,
                child: TextField(controller: _note, decoration: dec('Note to the agent (optional, sent with a denial)')),
              ),
              OutlinedButton(
                style: AppButtons.outlinedColored(Theme.of(context).colorScheme.error),
                onPressed: _busy ? null : () => _decide('deny'),
                child: Text(tr('Deny')),
              ),
              Tooltip(
                message: tr("Allow this tool (for shell: this program) for the rest of the agent's session"),
                child: OutlinedButton(onPressed: _busy ? null : () => _decide('always'), child: Text(tr('Always allow'))),
              ),
              FilledButton(onPressed: _busy ? null : () => _decide('allow'), child: Text(tr('Allow'))),
            ],
          ),
        ],
      ),
    );
  }
}

class ActivityPanel extends StatefulWidget {
  const ActivityPanel({super.key, required this.app});
  final AppController app;
  @override
  State<ActivityPanel> createState() => _ActivityPanelState();
}

class _ActivityPanelState extends State<ActivityPanel> {
  final _scroll = ScrollController();
  int? filter;
  bool showTeam = false, showThinking = true;
  int _lastVersion = -1;
  bool _showJump = false;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    filter = app.activityFilter;
    _scroll.addListener(() {
      if (_atBottom && _showJump) setState(() => _showJump = false);
    });
  }

  bool get _atBottom => !_scroll.hasClients || _scroll.position.maxScrollExtent - _scroll.offset < 80;

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  bool _visible(ActivityEntry e) {
    if (filter != null && e.slotId != filter) return false;
    if (!showThinking && e.kind == 'thinking') return false;
    if (!showTeam && (e.kind == 'tool_call' || e.kind == 'tool_result') && e.data['team'] == true) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final theme = Theme.of(context);
    if (app.activityFilter != filter && app.activityFilter != null) filter = app.activityFilter;

    // Results attach to their call; unmatched results stand alone
    final entries = app.activity.entries;
    final results = <String, List<ActivityEntry>>{};
    final calls = <String>{
      for (final e in entries)
        if (e.kind == 'tool_call' && e.data['tool_use_id'] is String) e.data['tool_use_id'] as String,
    };
    for (final e in entries) {
      final id = e.data['tool_use_id'];
      if (e.kind == 'tool_result' && id is String && calls.contains(id)) (results[id] ??= []).add(e);
    }
    final visible = [
      for (final e in entries)
        if (_visible(e) && !(e.kind == 'tool_result' && calls.contains(e.data['tool_use_id']))) e,
    ];
    if (_lastVersion != app.activity.version) {
      if (_atBottom || _lastVersion == -1) {
        _toBottom();
      } else {
        _showJump = true;
      }
      _lastVersion = app.activity.version;
    }

    final rows = <Widget>[];
    int? lastSlot;
    for (final e in visible) {
      if (e.slotId != lastSlot) {
        final slot = s.slotById(e.slotId);
        rows.add(
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 4),
            child: Row(
              children: [
                if (slot != null) Avatar.slot(slot, size: 20),
                const SizedBox(width: 8),
                Text(slot?.name ?? '?', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                if (slot?.role != null) Text(' · ${slot!.role}', style: TextStyle(fontSize: 12, color: theme.hintColor)),
              ],
            ),
          ),
        );
        lastSlot = e.slotId;
      }
      rows.add(_Step(key: ValueKey(e.id), app: app, e: e, results: results[e.data['tool_use_id']] ?? const []));
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: Wrap(
            key: TourKeys.actFilters,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              SizedBox(
                width: 180,
                child: Pick<int?>(
                  value: filter,
                  items: [(null, tr('all agents')), for (final sl in s.slots) (sl.id, sl.name)],
                  onChanged: (v) => setState(() {
                    filter = v;
                    app.activityFilter = v;
                  }),
                ),
              ),
              Checkbox(value: showTeam, onChanged: (v) => setState(() => showTeam = v ?? false)),
              Text(tr('team messages'), style: const TextStyle(fontSize: 12.5)),
              Checkbox(value: showThinking, onChanged: (v) => setState(() => showThinking = v ?? true)),
              Text(tr('thinking'), style: const TextStyle(fontSize: 12.5)),
              const SizedBox(width: 12),
              Text(
                tr(visible.length == 1 ? '{n} step' : '{n} steps', {'n': visible.length}),
                style: TextStyle(fontSize: 12, color: theme.hintColor),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: TourKeys.actSettings,
                onPressed: () {
                  final slot = s.slotById(filter) ?? (s.liveSlots.isNotEmpty ? s.liveSlots.first : null);
                  final sid = app.requireSid();
                  if (slot == null) return app.toast(tr('No agent selected'), ToastKind.warn);
                  if (sid != null) settingsDialog(context, app, sid, slot);
                },
                child: Text(tr('Agent settings')),
              ),
            ],
          ),
        ),
        KeyedSubtree(key: TourKeys.actApprovals, child: ApprovalCards(app: app)),
        Expanded(
          child: Stack(
            key: TourKeys.actList,
            children: [
              if (entries.isEmpty)
                EmptyNote(
                  '${tr('No activity yet. Steps appear here as agents think, read, edit and run commands.')}\n\n'
                  '${tr('Claude and Codex agents report every step; Gemini reports its tool calls.')}',
                )
              else
                SelectionArea(
                  child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: rows),
                ),
              if (_showJump)
                Positioned(
                  bottom: 16,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: FilledButton.tonal(
                      onPressed: () {
                        setState(() => _showJump = false);
                        _toBottom();
                      },
                      child: Text('${tr('Newest steps')} ↓'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({super.key, required this.app, required this.e, required this.results});
  final AppController app;
  final ActivityEntry e;
  final List<ActivityEntry> results;

  Widget _expander(BuildContext context, {required String icon, required Widget title, Widget? body, bool open = false, bool err = false}) {
    final theme = Theme.of(context);
    final time = Text(fmtTimeMs(e.ts), style: TextStyle(fontSize: 11, color: theme.hintColor));
    final head = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 22, child: Text(icon, style: const TextStyle(fontSize: 13))),
        Expanded(
          child: DefaultTextStyle.merge(
            style: TextStyle(fontSize: 13, color: err ? Palette.red : null),
            child: title,
          ),
        ),
        const SizedBox(width: 8),
        time,
      ],
    );
    if (body == null) return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: head);
    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: open,
        dense: true,
        tilePadding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        childrenPadding: const EdgeInsets.only(left: 22, bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: head,
        children: [body],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = e.data;
    final theme = Theme.of(context);
    switch (e.kind) {
      case 'thinking':
        final t = (e.detail ?? e.title).replaceAll(RegExp(r'\s+'), ' ');
        return _expander(
          context,
          icon: _stepIcon['thinking']!,
          title: Text(
            truncate(t, 160),
            style: TextStyle(color: theme.hintColor, fontStyle: FontStyle.italic),
          ),
          body: e.detail != null ? Text(e.detail!, style: TextStyle(fontSize: 12.5, color: theme.hintColor, height: 1.45)) : null,
        );
      case 'text':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(8)),
            child: RichMd(e.detail ?? '', app: app, selectable: false),
          ),
        );
      case 'tool_call':
        final tool = d['tool'] as String?;
        final input = d['input'] is Map ? (d['input'] as Map).cast<String, dynamic>() : <String, dynamic>{};
        final failed = d['status'] == 'failed' || results.any((r) => r.data['is_error'] == true);
        return _expander(
          context,
          icon: _toolIcon[tool] ?? _stepIcon['tool_call']!,
          err: failed,
          open: tool == 'Edit' || tool == 'MultiEdit',
          title: RichMd(tr(e.title), app: app, selectable: false, fontSize: 13),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              toolInput(app, tool, input),
              if (e.detail != null && e.detail!.isNotEmpty) outputBlock(context, 'Result', e.detail!, d['status'] == 'failed'),
              for (final r in results)
                outputBlock(
                  context,
                  r.data['is_error'] == true ? 'Error' : 'Result',
                  r.detail?.isNotEmpty == true ? r.detail! : tr('(empty)'),
                  r.data['is_error'] == true,
                ),
            ],
          ),
        );
      case 'tool_result':
        return _expander(
          context,
          icon: d['is_error'] == true ? '⚠' : '↳',
          err: d['is_error'] == true,
          title: Text(tr(e.title)),
          body: Mono(e.detail ?? ''),
        );
      case 'command':
        final code = d['exit_code'];
        final failed = code != null && code != 0;
        return _expander(
          context,
          icon: _stepIcon['command']!,
          err: failed,
          title: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: e.title,
                  style: const TextStyle(fontFamily: 'Menlo', fontSize: 12.5),
                ),
                if (code != null)
                  TextSpan(
                    text: '  ${tr('exit {code}', {'code': code})}',
                    style: TextStyle(color: theme.hintColor),
                  ),
              ],
            ),
          ),
          body: outputBlock(context, 'Output', e.detail?.isNotEmpty == true ? e.detail! : tr('(no output)'), failed),
        );
      case 'file_change':
        return _expander(
          context,
          icon: _stepIcon['file_change']!,
          open: true,
          title: RichMd(tr(e.title), app: app, selectable: false, fontSize: 13),
          body: changesDiff(app, d['changes'] is List ? d['changes'] as List : const []),
        );
      case 'approval':
        final color = d['allowed'] == false
            ? Palette.red
            : d['allowed'] == true
            ? Palette.green
            : theme.hintColor;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text('✋ ${tr(e.title)}${e.detail != null ? ' — ${e.detail}' : ''}', style: TextStyle(fontSize: 12.5, color: color)),
        );
      case 'turn_end':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(tr(e.title), style: TextStyle(fontSize: 11.5, color: theme.hintColor)),
              ),
              const Expanded(child: Divider()),
            ],
          ),
        );
      case 'error':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            '⚠ ${tr(e.title)}${e.detail != null ? ' — ${tr(e.detail)}' : ''}',
            style: const TextStyle(fontSize: 12.5, color: Palette.red),
          ),
        );
      default:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text(tr(e.title), style: TextStyle(fontSize: 12.5, color: theme.hintColor)),
        );
    }
  }
}
