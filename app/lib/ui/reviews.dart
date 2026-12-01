// Cross-review: deliverables reviewed independently by agents of other vendors
// (backend shared/reviews.ts). The person rules only when reviewers disagree.
import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'dialogs.dart';
import 'tour.dart';
import 'widgets.dart';

const _statusOrder = {'disputed': 0, 'pending': 1, 'revise': 2, 'agreed': 3, 'decided': 4};

(String, Color) reviewStatus(String s) => switch (s) {
  'disputed' => ('Needs your ruling', Palette.red),
  'pending' => ('Under review', Palette.blue),
  'revise' => ('Revising', Palette.yellow),
  'agreed' => ('Passed', Palette.green),
  'decided' => ('Ruled', Palette.purple),
  _ => (s, Palette.grey),
};

(String, Color) verdictLabel(String v) => switch (v) {
  'accept' => ('Accept', Palette.green),
  'minor' => ('Minor revision', Palette.cyan),
  'major' => ('Major revision', Palette.yellow),
  'reject' => ('Reject', Palette.red),
  _ => (v, Palette.grey),
};

String _vendor(String type) => switch (type) {
  'claude' => 'Claude',
  'codex' => 'Codex',
  'gemini' => 'Gemini',
  'api' => 'API',
  'custom' => 'CLI',
  _ => type,
};

class ReviewsPanel extends StatelessWidget {
  const ReviewsPanel({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final reviews = [...s.reviews]
      ..sort((a, b) {
        final o = (_statusOrder[a.status] ?? 9).compareTo(_statusOrder[b.status] ?? 9);
        return o != 0 ? o : b.updatedAt.compareTo(a.updatedAt);
      });
    final theme = Theme.of(context);
    if (reviews.isEmpty) {
      return EmptyNote(
        tr(
          'No reviews yet. When an agent finishes a proposal, analysis, figure or draft it calls request_review: '
          'teammates from other vendors check it independently, and anything they disagree on comes here for you to decide.',
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          key: TourKeys.revIntro,
          tr('Each deliverable is checked independently by agents of other vendors. You only need to rule on the ones they disagree on.'),
          style: TextStyle(fontSize: 12.5, color: theme.hintColor),
        ),
        const SizedBox(height: 10),
        for (final (i, r) in reviews.indexed) _ReviewCard(key: i == 0 ? TourKeys.revCard : null, app: app, review: r),
      ],
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({super.key, required this.app, required this.review});
  final AppController app;
  final Review review;

  @override
  Widget build(BuildContext context) {
    final r = review;
    final theme = Theme.of(context);
    final (label, color) = reviewStatus(r.status);
    final hint = TextStyle(fontSize: 12, color: theme.hintColor);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CardBox(
        title: '${r.id} · ${r.title}',
        trailing: Badge2(tr(label), color: color),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Badge2(tr(r.kind)),
                if (r.round > 1) Badge2(tr('Round {n}', {'n': r.round})),
                Text(tr('by {name} ({vendor})', {'name': r.author.name, 'vendor': _vendor(r.author.type)}), style: hint),
                if (r.waitingFor.isNotEmpty)
                  Text('· ${tr('waiting for {names}', {'names': r.waitingFor.map((p) => p.name).join(', ')})}', style: hint),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(r.artifact, style: const TextStyle(fontSize: 12.5)),
            if (r.notes != null && r.notes!.isNotEmpty) ...[const SizedBox(height: 4), Text('${tr('Notes')}: ${r.notes}', style: hint)],
            if (r.dispute != null) ...[
              const SizedBox(height: 8),
              Text(
                r.dispute!.startsWith('Reviewers disagree: ') ? '${tr('Reviewers disagree')}：${r.dispute!.substring(20)}' : tr(r.dispute!),
                style: const TextStyle(fontSize: 12.5, color: Palette.red, fontWeight: FontWeight.w600),
              ),
            ],
            for (final (i, v) in r.verdicts.indexed) _VerdictTile(key: i == 0 && key == TourKeys.revCard ? TourKeys.revVerdict : null, v: v),
            if (r.reply != null) ...[
              const SizedBox(height: 8),
              Text(
                '${tr(r.reply!['stance'] == 'dispute' ? 'The author disputes the points' : 'The author accepts the points')}: ${r.reply!['text'] ?? ''}',
                style: const TextStyle(fontSize: 12.5),
              ),
            ],
            if (r.decision != null) ...[
              const SizedBox(height: 8),
              Text(
                '${tr('Your ruling')}: ${tr(_rulingLabel(r.decision!['ruling'] as String? ?? ''))}'
                '${(r.decision!['text'] as String? ?? '').isNotEmpty ? ' — ${r.decision!['text']}' : ''}',
                style: const TextStyle(fontSize: 12.5, color: Palette.purple),
              ),
            ],
            if (r.status == 'disputed' || r.status == 'revise' || r.status == 'agreed') ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: r.status == 'disputed'
                    ? FilledButton.icon(
                        icon: const Icon(Icons.gavel_outlined, size: 16),
                        label: Text(tr('Rule')),
                        onPressed: () => _ruleDialog(context, app, r),
                      )
                    : TextButton(onPressed: () => _ruleDialog(context, app, r), child: Text(tr('Overrule'))),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _rulingLabel(String r) => switch (r) {
  'accept' => 'Accept as is',
  'revise' => 'Revise',
  'reject' => 'Reject',
  _ => r,
};

class _VerdictTile extends StatelessWidget {
  const _VerdictTile({super.key, required this.v});
  final ReviewVerdict v;
  @override
  Widget build(BuildContext context) {
    final (label, color) = verdictLabel(v.verdict);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          dense: true,
          initiallyExpanded: v.verdict == 'major' || v.verdict == 'reject',
          title: Row(
            children: [
              Flexible(
                child: Text(
                  '${v.name} (${_vendor(v.type)})',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              Badge2(tr(label), color: color),
            ],
          ),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: SelectableText(v.points, style: const TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _ruleDialog(BuildContext context, AppController app, Review r) async {
  final sid = app.requireSid();
  if (sid == null) return;
  var ruling = r.verdicts.any((v) => v.verdict == 'major' || v.verdict == 'reject') ? 'revise' : 'accept';
  final note = TextEditingController();
  await formDialog(
    context,
    title: tr('Rule on {id}', {'id': r.id}),
    sub: r.title,
    submitLabel: 'Send ruling',
    body: (ctx, setState) => RadioGroup<String>(
      groupValue: ruling,
      onChanged: (v) => setState(() => ruling = v ?? ruling),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final opt in ['accept', 'revise', 'reject'])
            RadioListTile<String>(
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: opt,
              title: Text(tr(_rulingLabel(opt))),
              subtitle: Text(
                tr(switch (opt) {
                  'accept' => 'The work stands; the team moves on.',
                  'revise' => 'The author fixes it and asks for another round.',
                  _ => 'Drop it; the team takes another approach.',
                }),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: note,
            minLines: 2,
            maxLines: 6,
            decoration: dec(tr('Which points stand, which do not, and why (sent to the author and reviewers)')),
          ),
        ],
      ),
    ),
    onSubmit: () async {
      await app.post('reviews/decide', {'session_id': sid, 'review_id': r.id, 'ruling': ruling, 'text': note.text.trim()});
      app.toast(tr('Ruling sent'), ToastKind.ok);
    },
  );
}
