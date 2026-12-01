// The Changes tab: what the agents changed in the project (git working tree vs
// HEAD), file by file with diffs; selected files can be committed or discarded.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'activity.dart' show DiffView, unifiedDiff;
import 'agents.dart' show mergeWorkspaceAction;
import 'dialogs.dart';
import 'tour.dart';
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
                key: TourKeys.chgShowing,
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
                    icon: const Icon(Icons.merge_rounded, size: 16),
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
    // Committed or discarded: its diff leaves the preview pane
    final shown = app.previewDiff?['path'];
    if (shown != null && !files.any((f) => f.path == shown)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (app.previewDiff?['path'] == shown) app.closeDiff();
      });
    }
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
          Flexible(
            child: KeyedSubtree(key: TourKeys.chgBranch, child: BranchMenu(app: app, fallback: g['branch'] as String?)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              tr(files.length == 1 ? '{n} changed file' : '{n} changed files', {'n': files.length}),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: theme.hintColor),
            ),
          ),
          KeyedSubtree(key: TourKeys.chgPr, child: PrButton(app: app, compact: MediaQuery.sizeOf(context).width < 700)),
          IconButton(
            tooltip: tr('Refresh'),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            onPressed: () {
              app.loadGit();
              app.loadPr();
            },
          ),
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
      key: TourKeys.chgList,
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
          HoverInk(
            onTap: () {
              setState(() => _open = f.path);
              // Wide screens show the diff in the right-hand preview pane; phones in a sheet
              if (narrow) {
                _showDiffSheet(context, f);
              } else {
                app.openDiff(f.raw);
              }
            },
            child: Container(
              color: app.previewDiff?['path'] == f.path && !narrow ? theme.colorScheme.primary.withValues(alpha: 0.1) : null,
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
          key: TourKeys.chgCommit,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(controller: _message, minLines: 1, maxLines: 4, decoration: dec('Commit message')),
          const SizedBox(height: 8),
          Row(
            children: [
              OutlinedButton(
                style: AppButtons.outlinedColored(Palette.red),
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
                icon: const Icon(Icons.check_rounded, size: 16),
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
    // The diff opens in the right-hand preview pane (app.openDiff), so the list takes the full width
    return Column(
      children: [
        header,
        Expanded(child: list),
        actions,
      ],
    );
  }

  void _showDiffSheet(BuildContext context, ChangedFile f) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.85,
        child: DiffPane(app: app, file: f),
      ),
    );
  }
}

class DiffPane extends StatefulWidget {
  const DiffPane({super.key, required this.app, required this.file, this.onClose});
  final AppController app;
  final ChangedFile file;
  /// Shown as a close button (the diff in the right-hand preview pane)
  final VoidCallback? onClose;
  @override
  State<DiffPane> createState() => _DiffPaneState();
}

class _DiffPaneState extends State<DiffPane> {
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
              if (widget.onClose != null)
                IconButton(tooltip: tr('Close'), icon: const Icon(Icons.close_rounded, size: 18), onPressed: widget.onClose),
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

// --- Branches, push / pull, pull requests ---

/// The branch of the shown checkout, with switch / new branch / pull / push (the main folder only switches).
class BranchMenu extends StatelessWidget {
  const BranchMenu({super.key, required this.app, this.fallback});
  final AppController app;
  final String? fallback;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = app.branches;
    final current = b?['current'] as String? ?? fallback;
    final list = [for (final x in (b?['branches'] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
    final me = list.where((x) => x['current'] == true).firstOrNull;
    final ahead = me?['ahead'] as int? ?? 0, behind = me?['behind'] as int? ?? 0;
    final hasRemote = b?['remote'] != null;
    final upstream = me?['upstream'] as String?;
    final workspace = app.changesSlot != null;
    final sid = app.sid;

    Future<void> act(String label, String op, [Json extra = const {}]) async {
      final r = await app.run(label, () => app.post('git/$op', {...app.gitScope, ...extra}));
      if (r != null) {
        await app.loadGit();
        await app.loadBranches();
        if (op == 'push') app.loadPr();
      }
    }

    return GlassDropdownButton<VoidCallback>(
      tooltip: tr('Branch'),
      dropdownWidth: 220,
      onSelected: (f) => f(),
      items: [
        if (!workspace) ...[
          for (final x in list)
            GlassDropdownItem(
              value: () => act('Switch branch', 'switch', {'branch': x['name']}),
              enabled: x['current'] != true,
              icon: x['current'] == true ? Icons.check_rounded : Icons.call_split_rounded,
              label: '${x['name']}',
            ),
          GlassDropdownItem(
            value: () async {
              final name = await promptDialog(context, title: tr('New branch'), label: 'Branch name', sid: sid);
              if (name != null) await act('New branch', 'branch', {'name': name});
            },
            icon: Icons.add_rounded,
            label: tr('New branch…'),
          ),
        ],
        GlassDropdownItem(
          value: () => act('Pull', 'pull'),
          enabled: upstream != null,
          dividerBefore: !workspace,
          icon: Icons.download_rounded,
          label: tr('Pull (fast-forward only)'),
        ),
        GlassDropdownItem(
          value: () async {
            final ok = await confirmDialog(
              context,
              title: tr('Push {branch}?', {'branch': current ?? ''}),
              sid: sid,
              message: tr('Its commits are sent to {remote}.', {'remote': '${b?['remote'] ?? 'origin'}'}),
              confirmLabel: 'Push',
            );
            if (ok) await act('Push', 'push');
          },
          enabled: hasRemote,
          icon: Icons.upload_rounded,
          label: tr('Push'),
        ),
      ],
      customButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.call_split_rounded, size: 16),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              current ?? tr('(no branch)'),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          if (ahead > 0 || behind > 0) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: tr('{a} commit(s) to push, {b} to pull', {'a': ahead, 'b': behind}),
              child: Text(
                '${ahead > 0 ? '↑$ahead' : ''}${behind > 0 ? ' ↓$behind' : ''}',
                style: TextStyle(fontSize: 12, color: theme.hintColor),
              ),
            ),
          ] else if (hasRemote && upstream == null) ...[
            const SizedBox(width: 6),
            Text(tr('not pushed'), style: TextStyle(fontSize: 12, color: theme.hintColor)),
          ],
          const Icon(Icons.expand_more_rounded, size: 18),
        ],
      ),
    );
  }
}

/// The open PR of the branch (a link), or a button to create one.
class PrButton extends StatelessWidget {
  const PrButton({super.key, required this.app, this.compact = false});
  final AppController app;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final b = app.branches;
    if (b == null || b['remote'] == null) return const SizedBox.shrink();
    final pr = app.pr;
    if (pr != null && pr['url'] is String) {
      final draft = pr['isDraft'] == true;
      return Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Tooltip(
          message: '${pr['title'] ?? ''}\n${pr['url']}',
          child: ActionChip(
            avatar: Icon(Icons.merge_rounded, size: 16, color: pr['state'] == 'MERGED' ? Palette.purple : Palette.green),
            label: Text(
              compact
                  ? '#${pr['number']}'
                  : 'PR #${pr['number']}${draft ? ' · ${tr('draft')}' : ''} · ${tr('${pr['state']}'.toLowerCase())}',
              style: const TextStyle(fontSize: 12),
            ),
            onPressed: () => launchUrl(Uri.parse(pr['url'] as String), mode: LaunchMode.externalApplication),
          ),
        ),
      );
    }
    final workspace = app.changesSlot != null;
    if (compact) {
      return IconButton(
        tooltip: tr(workspace ? 'Push & create PR' : 'Create PR'),
        icon: const Icon(Icons.merge_rounded, size: 18),
        onPressed: b['gh'] != true
            ? () => app.toast(tr('Creating a pull request needs the GitHub CLI: install gh and run gh auth login'), ToastKind.warn)
            : () => createPrDialog(context, app),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: OutlinedButton.icon(
        icon: const Icon(Icons.merge_rounded, size: 16),
        label: Text(tr(workspace ? 'Push & create PR' : 'Create PR')),
        onPressed: b['gh'] != true
            ? () => app.toast(tr('Creating a pull request needs the GitHub CLI: install gh and run gh auth login'), ToastKind.warn)
            : () => createPrDialog(context, app),
      ),
    );
  }
}

Future<void> createPrDialog(BuildContext context, AppController app) async {
  final b = app.branches ?? const {};
  final s = app.state!;
  final slot = s.slotById(app.changesSlot);
  final current = b['current'] as String? ?? '';
  final names = [for (final x in (b['branches'] as List? ?? const [])) '${(x as Map)['name']}']..remove(current);
  var base = (b['base'] as String?) != current && names.contains(b['base']) ? b['base'] as String : (names.isNotEmpty ? names.first : '');
  final title = TextEditingController(text: slot != null ? tr('Work of {name}', {'name': slot.name}) : '');
  final body = TextEditingController();
  var draft = false;
  String? url;
  final ok = await formDialog(
    context,
    title: slot != null ? 'Push & create PR' : 'Create PR',
    sub: '$current → ${b['remote'] ?? 'origin'}',
    submitLabel: 'Create PR',
    body: (ctx, update) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow('Title', TextField(controller: title, autofocus: true, decoration: dec())),
        FieldRow('Description', TextField(controller: body, minLines: 4, maxLines: 10, decoration: dec('optional'))),
        FieldRow(
          'Merge into',
          names.isEmpty
              ? Padding(padding: const EdgeInsets.only(top: 10), child: Text(tr('the repository\'s default branch')))
              : boxed(
                  ctx,
                  Pick<String>(value: base, items: [for (final n in names) (n, n)], onChanged: (v) => update(() => base = v ?? base)),
                ),
        ),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: draft,
          onChanged: (v) => update(() => draft = v ?? false),
          title: Text(tr('Draft pull request'), style: const TextStyle(fontSize: 13)),
        ),
        Text(
          tr(
            slot != null
                ? 'The agent\'s uncommitted work is committed to its branch {branch}, pushed, and a pull request is opened on GitHub.'
                : 'The branch {branch} is pushed and a pull request is opened on GitHub. Uncommitted changes are not included: commit them first.',
            {'branch': current},
          ),
          style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor),
        ),
      ],
    ),
    onSubmit: () async {
      if (title.text.trim().isEmpty) throw Exception(tr('A title is required'));
      final r = await app.post('git/pr', {
        ...app.gitScope,
        'title': title.text.trim(),
        'body': body.text,
        if (base.isNotEmpty) 'base': base,
        'draft': draft,
      });
      url = (r as Map?)?['url'] as String?;
    },
  );
  if (!ok) return;
  app.toast(tr('Pull request created'), ToastKind.ok);
  await app.loadGit();
  await app.loadBranches();
  await app.loadPr();
  if (url != null) await launchUrl(Uri.parse(url!), mode: LaunchMode.externalApplication);
}
