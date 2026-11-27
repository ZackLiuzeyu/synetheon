// The Changes tab: what the agents changed in the project (git working tree vs
// HEAD), file by file with diffs; selected files can be committed or discarded.
import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'activity.dart' show DiffView, unifiedDiff;
import 'agents.dart' show mergeWorkspaceAction;
import 'dialogs.dart';
import 'widgets.dart';

class ChangedFile {
  ChangedFile(this.raw);
  final Json raw;
  String get path => raw['path'] as String? ?? '';
  String? get from => raw['from'] as String?;
  String get status => raw['status'] as String? ?? 'modified';
  int? get additions => raw['additions'] as int?;
  int? get deletions => raw['deletions'] as int?;
  bool get binary => raw['binary'] == true;
}

const _statusLetter = {
  'modified': ('M', Palette.yellow),
  'added': ('A', Palette.green),
  'untracked': ('U', Palette.green),
  'deleted': ('D', Palette.red),
  'renamed': ('R', Palette.blue),
  'conflict': ('!', Palette.red),
  'typechange': ('T', Palette.purple),
};

class ChangesPanel extends StatefulWidget {
  const ChangesPanel({super.key, required this.app});
  final AppController app;
  @override
  State<ChangesPanel> createState() => _ChangesPanelState();
}

class _ChangesPanelState extends State<ChangesPanel> {
  final _selected = <String>{};
  final _message = TextEditingController();
  String? _open;
  bool _busy = false;
  String? _sid;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    app.loadGit();
  }

  Future<void> _act(String label, Future<dynamic> Function() fn) async {
    setState(() => _busy = true);
    final r = await app.run(label, fn);
    if (r != null) {
      _selected.clear();
      await app.loadGit();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final picker = _picker(context);
    final content = _body(context);
    return picker == null
        ? content
        : Column(
            children: [
              picker,
              Expanded(child: content),
            ],
          );
  }

  Widget? _picker(BuildContext context) {
    final theme = Theme.of(context);
    final s = app.state!;
    // Which checkout: the main folder or one isolated agent's workspace
    final isolated = [
      for (final sl in s.slots)
        if (sl.workspace != null) sl,
    ];
    if (app.changesSlot != null && !isolated.any((sl) => sl.id == app.changesSlot)) app.changesSlot = null;
    final scopeSlot = s.slotById(app.changesSlot);
    return isolated.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            child: Row(
              children: [
                Text(tr('Showing'), style: TextStyle(fontSize: 12.5, color: theme.hintColor)),
                const SizedBox(width: 8),
                SizedBox(
                  width: 280,
                  child: boxed(
                    context,
                    Pick<int?>(
                      value: app.changesSlot,
                      items: [
                        (null, tr('Main project folder')),
                        for (final sl in isolated) (sl.id, tr('Workspace of {name}', {'name': sl.name})),
                      ],
                      onChanged: (v) => app.showChanges(v),
                    ),
                  ),
                ),
                const Spacer(),
                if (scopeSlot != null)
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.merge, size: 16),
                    label: Text(tr('Merge into main folder')),
                    onPressed: _busy ? null : () => mergeWorkspaceAction(context, app, scopeSlot),
                  ),
              ],
            ),
          );
  }

  Widget _body(BuildContext context) {
    final theme = Theme.of(context);
    final s = app.state!;
    if (_sid != s.sessionId) {
      _sid = s.sessionId;
      _selected.clear();
      _open = null;
    }
    final g = app.git;
    if (g == null) {
      return app.gitError != null ? EmptyNote(tr(app.gitError)) : const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (g['repo'] != true) {
      return EmptyNote(
        tr('This project is not a git repository, so changes cannot be tracked.'),
        action: FilledButton(
          onPressed: _busy ? null : () => _act('Initialize git', () => app.post('git/init', {'session_id': s.sessionId})),
          child: Text(tr('Initialize git')),
        ),
      );
    }
    final files = [for (final f in (g['files'] as List? ?? const [])) ChangedFile((f as Map).cast())];
    _selected.removeWhere((p) => !files.any((f) => f.path == p));
    if (_open != null && !files.any((f) => f.path == _open)) _open = null;
    _open ??= files.isNotEmpty ? files.first.path : null;
    final target = _selected.isNotEmpty ? _selected.toList() : [for (final f in files) f.path];
    final narrow = MediaQuery.sizeOf(context).width < 900;

    final header = Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          const Icon(Icons.call_split, size: 16),
          const SizedBox(width: 6),
          Text(g['branch'] as String? ?? tr('(no branch)'), style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(width: 12),
          Text(
            tr(files.length == 1 ? '{n} changed file' : '{n} changed files', {'n': files.length}),
            style: TextStyle(fontSize: 12.5, color: theme.hintColor),
          ),
          const Spacer(),
          IconButton(tooltip: tr('Refresh'), icon: const Icon(Icons.refresh, size: 18), onPressed: app.loadGit),
        ],
      ),
    );

    if (files.isEmpty) {
      return Column(
        children: [
          header,
          Expanded(child: EmptyNote(tr('No changes since the last commit.'))),
        ],
      );
    }

    final list = ListView(
      children: [
        CheckboxListTile(
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          value: _selected.length == files.length ? true : (_selected.isEmpty ? false : null),
          tristate: true,
          onChanged: (_) =>
              setState(() => _selected.length == files.length ? _selected.clear() : _selected.addAll(files.map((f) => f.path))),
          title: Text(tr('Select all'), style: const TextStyle(fontSize: 12.5)),
        ),
        for (final f in files)
          InkWell(
            onTap: () {
              setState(() => _open = f.path);
              if (narrow) _showDiffSheet(context, f);
            },
            child: Container(
              color: _open == f.path && !narrow ? theme.colorScheme.primary.withValues(alpha: 0.1) : null,
              padding: const EdgeInsets.only(right: 10),
              child: Row(
                children: [
                  Checkbox(
                    value: _selected.contains(f.path),
                    onChanged: (v) => setState(() => v == true ? _selected.add(f.path) : _selected.remove(f.path)),
                  ),
                  SizedBox(
                    width: 18,
                    child: Text(
                      _statusLetter[f.status]?.$1 ?? 'M',
                      style: TextStyle(fontWeight: FontWeight.w800, color: _statusLetter[f.status]?.$2 ?? Palette.yellow),
                    ),
                  ),
                  Expanded(
                    child: Tooltip(
                      message: f.from != null ? '${f.from} → ${f.path}' : f.path,
                      child: Text(f.path, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                  if (f.binary)
                    Text(tr('binary'), style: TextStyle(fontSize: 11.5, color: theme.hintColor))
                  else ...[
                    if ((f.additions ?? 0) > 0) Text('+${f.additions}', style: const TextStyle(fontSize: 11.5, color: Palette.green)),
                    const SizedBox(width: 4),
                    if ((f.deletions ?? 0) > 0) Text('−${f.deletions}', style: const TextStyle(fontSize: 11.5, color: Palette.red)),
                  ],
                ],
              ),
            ),
          ),
      ],
    );

    final actions = Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: _message, minLines: 1, maxLines: 4, decoration: dec('Commit message')),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: Palette.red),
                onPressed: _busy
                    ? null
                    : () async {
                        final ok = await confirmDialog(
                          context,
                          title: tr('Discard changes?'),
                          sid: s.sessionId,
                          message:
                              '${tr('These files go back to the last commit; new files are deleted. This cannot be undone.')}\n\n'
                              '${target.take(12).map((p) => '• $p').join('\n')}${target.length > 12 ? '\n…' : ''}',
                          confirmLabel: 'Discard',
                          danger: true,
                        );
                        if (ok) await _act('Discard', () => app.post('git/discard', {...app.gitScope, 'paths': target}));
                      },
                child: Text(_selected.isEmpty ? tr('Discard all') : tr('Discard selected')),
              ),
              const Spacer(),
              FilledButton.icon(
                icon: const Icon(Icons.check, size: 16),
                onPressed: _busy
                    ? null
                    : () async {
                        if (_message.text.trim().isEmpty) return app.toast(tr('A commit message is required'), ToastKind.warn);
                        await _act(
                          'Commit',
                          () => app.post('git/commit', {...app.gitScope, 'message': _message.text.trim(), 'paths': target}),
                        );
                        if (app.changesCount == 0 || _selected.isEmpty) _message.clear();
                      },
                label: Text(_selected.isEmpty ? tr('Commit all') : tr('Commit {n} selected', {'n': _selected.length})),
              ),
            ],
          ),
        ],
      ),
    );

    if (narrow) {
      return Column(
        children: [
          header,
          Expanded(child: list),
          actions,
        ],
      );
    }
    final open = files.where((f) => f.path == _open).firstOrNull;
    return Column(
      children: [
        header,
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 340,
                child: Column(
                  children: [
                    Expanded(child: list),
                    actions,
                  ],
                ),
              ),
              VerticalDivider(width: 1, color: theme.dividerColor),
              Expanded(
                child: open == null ? const SizedBox.shrink() : _DiffPane(key: ValueKey(open.path), app: app, file: open),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showDiffSheet(BuildContext context, ChangedFile f) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.85,
        child: _DiffPane(app: app, file: f),
      ),
    );
  }
}

class _DiffPane extends StatefulWidget {
  const _DiffPane({super.key, required this.app, required this.file});
  final AppController app;
  final ChangedFile file;
  @override
  State<_DiffPane> createState() => _DiffPaneState();
}

class _DiffPaneState extends State<_DiffPane> {
  late Future<Json?> _diff = widget.app.gitDiff(widget.file.path);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = widget.file;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(f.from != null ? '${f.from} → ${f.path}' : f.path, style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              if (f.status != 'deleted')
                TextButton.icon(
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: Text(tr('Preview')),
                  onPressed: () => widget.app.openPreview(f.path),
                ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<Json?>(
            future: _diff,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
              if (snap.hasError) return EmptyNote(tr('${snap.error}'));
              final d = snap.data;
              if (d == null) return const SizedBox.shrink();
              if (d['binary'] == true || f.binary) return EmptyNote(tr('Binary file — no text diff.'));
              final text = d['diff'] as String? ?? '';
              if (text.isEmpty) return EmptyNote(tr('No text changes.'));
              // Skip git's header lines, keep the hunks
              final lines = text.split('\n');
              final start = lines.indexWhere((l) => l.startsWith('@@'));
              return SelectionArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DiffView(unifiedDiff(lines.sublist(start < 0 ? 0 : start).join('\n')), maxLines: 20000),
                      if (d['truncated'] == true)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(tr('The diff is too large to show in full.'), style: TextStyle(color: theme.hintColor, fontSize: 12)),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
