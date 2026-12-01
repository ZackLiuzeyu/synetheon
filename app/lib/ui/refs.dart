// Reference check: every reference of a manuscript (or a pasted list) looked up in
// Crossref and PubMed (backend refs/check, shared/literature.ts).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'dialogs.dart';
import 'widgets.dart';

const _status = {
  'verified': ('✅', 'Verified', Palette.green),
  'mismatch': ('⚠️', 'Mismatch', Palette.yellow),
  'unconfirmed': ('❓', 'Unconfirmed', Palette.yellow),
  'not_found': ('❌', 'Not found', Palette.red),
  'retracted': ('🚫', 'Retracted', Palette.red),
  'error': ('⚠️', 'Check failed', Palette.grey),
};

/// Check the references of a project file (path) or of pasted text.
Future<void> checkReferencesDialog(BuildContext context, AppController app, {String? path}) async {
  final sid = app.requireSid();
  if (sid == null) return;
  final text = TextEditingController();
  if (path == null) {
    final go = await formDialog(
      context,
      title: 'Check references',
      sub: sid,
      submitLabel: 'Check',
      wide: true,
      body: (ctx, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Paste a reference list (one per line or numbered), or a whole manuscript with a References / 参考文献 section.'),
            style: TextStyle(fontSize: 12.5, color: Theme.of(ctx).hintColor),
          ),
          const SizedBox(height: 8),
          TextField(controller: text, minLines: 10, maxLines: 18, decoration: dec()),
        ],
      ),
      onSubmit: () async {
        if (text.text.trim().isEmpty) throw Exception(tr('Paste the references first'));
      },
    );
    if (!go || !context.mounted) return;
  }
  await showDialog<void>(
    context: context,
    builder: (ctx) => _RefsResult(app: app, sid: sid, path: path, text: path == null ? text.text : null),
  );
}

class _RefsResult extends StatefulWidget {
  const _RefsResult({required this.app, required this.sid, this.path, this.text});
  final AppController app;
  final String sid;
  final String? path, text;
  @override
  State<_RefsResult> createState() => _RefsResultState();
}

class _RefsResultState extends State<_RefsResult> {
  late final Future<Json> _run = () async {
    final r = await widget.app.post('refs/check', {
      'session_id': widget.sid,
      if (widget.path != null) 'path': widget.path,
      if (widget.text != null) 'text': widget.text,
    });
    return (r as Map).cast<String, dynamic>();
  }();

  String _report(Json r) {
    final b = StringBuffer('# ${tr('Reference check')}${widget.path != null ? ' — ${widget.path}' : ''}\n\n');
    final count = (r['count'] as Map?) ?? {};
    b.writeln(
      _status.entries.where((e) => (count[e.key] ?? 0) > 0).map((e) => '${e.value.$1} ${tr(e.value.$2)}: ${count[e.key]}').join(' · '),
    );
    b.writeln();
    var i = 0;
    for (final x in (r['results'] as List)) {
      i++;
      final res = (x['result'] as Map);
      final st = _status[res['status']] ?? _status['error']!;
      b.writeln('$i. ${st.$1} **${tr(st.$2)}** — ${x['ref']}');
      for (final issue in (res['issues'] as List? ?? const [])) {
        b.writeln('   - ${tr('$issue')}');
      }
      final rec = res['record'] as Map?;
      if (rec?['url'] != null) b.writeln('   - ${rec!['url']}');
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(tr('Reference check')),
      content: SizedBox(
        width: 860,
        height: 560,
        child: FutureBuilder<Json>(
          future: _run,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(strokeWidth: 2.5),
                    const SizedBox(height: 14),
                    Text(tr('Looking every reference up in Crossref and PubMed…')),
                    Text(tr('About a second per reference.'), style: TextStyle(fontSize: 12, color: theme.hintColor)),
                  ],
                ),
              );
            }
            if (snap.hasError) return EmptyNote(tr('${snap.error}'));
            final r = snap.data!;
            final count = (r['count'] as Map?) ?? {};
            final results = (r['results'] as List).cast<Map>();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final e in _status.entries)
                      if ((count[e.key] ?? 0) > 0) Badge2('${e.value.$1} ${tr(e.value.$2)} ${count[e.key]}', color: e.value.$3),
                    if (r['section'] == false)
                      Badge2(tr('no References heading found — every line was taken as a reference'), color: Palette.grey),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.separated(
                    itemCount: results.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final res = (results[i]['result'] as Map).cast<String, dynamic>();
                      final st = _status[res['status']] ?? _status['error']!;
                      final rec = (res['record'] as Map?)?.cast<String, dynamic>();
                      final issues = [for (final x in (res['issues'] as List? ?? const [])) '$x'];
                      final candidates = [for (final x in (res['candidates'] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text('${i + 1}.', style: TextStyle(color: theme.hintColor)),
                            ),
                            SizedBox(width: 110, child: Badge2('${st.$1} ${tr(st.$2)}', color: st.$3)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SelectableText('${results[i]['ref']}', style: const TextStyle(fontSize: 12.5)),
                                  for (final issue in issues)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        '• ${tr(issue)}',
                                        style: TextStyle(fontSize: 12, color: st.$3 == Palette.green ? theme.hintColor : st.$3),
                                      ),
                                    ),
                                  if (rec?['url'] != null)
                                    HoverInk(
                                      onTap: () => launchUrl(Uri.parse(rec['url'] as String), mode: LaunchMode.externalApplication),
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text(
                                          '${rec!['title']} (${rec['journal'] ?? ''} ${rec['year'] ?? ''}) ↗',
                                          style: TextStyle(fontSize: 12, color: theme.colorScheme.primary),
                                        ),
                                      ),
                                    ),
                                  for (final c in candidates.take(2))
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        '${tr('Closest real work')}: ${c['title']} (${c['year'] ?? ''})',
                                        style: TextStyle(fontSize: 11.5, color: theme.hintColor),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        FutureBuilder<Json>(
          future: _run,
          builder: (context, snap) => TextButton.icon(
            icon: const Icon(Icons.content_copy_outlined, size: 16),
            label: Text(tr('Copy report')),
            onPressed: snap.hasData
                ? () async {
                    await Clipboard.setData(ClipboardData(text: _report(snap.data!)));
                    widget.app.toast(tr('Copied'), ToastKind.ok);
                  }
                : null,
          ),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Close'))),
      ],
    );
  }
}
