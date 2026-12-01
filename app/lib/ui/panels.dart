import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'agents.dart';
import 'dialogs.dart';
import 'tour.dart';
import 'widgets.dart';

List<(int?, String)> _agentItems(DashboardState s, {bool unassigned = false, int? keep}) => [
  if (unassigned) (null, tr('unassigned')),
  for (final sl in s.slots)
    if (!sl.released || sl.id == keep) (sl.id, '${sl.name}${sl.role != null ? ' · ${sl.role}' : ''}'),
];

// --- Plan ---

class PlanPanel extends StatefulWidget {
  const PlanPanel({super.key, required this.app});
  final AppController app;
  @override
  State<PlanPanel> createState() => _PlanPanelState();
}

class _PlanPanelState extends State<PlanPanel> {
  final _label = TextEditingController();
  int? _assignee;

  AppController get app => widget.app;

  Future<void> _add() async {
    final sid = app.requireSid();
    final label = _label.text.trim();
    if (sid == null || label.isEmpty) return;
    final r = await app.run('Add task', () async {
      await app.post('plan/add', {'session_id': sid, 'label': label, 'slot_id': _assignee});
      return {'message': 'Task added'};
    });
    if (r != null) _label.clear();
  }

  Future<void> _edit(PlanItem item, Json patch) async {
    final sid = app.requireSid();
    if (sid == null) return;
    await app.run('Update task', () async {
      await app.post('plan/edit', {'session_id': sid, 'item_id': item.id, ...patch});
      return {'message': 'Task updated'};
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final plan = s.plan;
    final theme = Theme.of(context);
    const icons = {'done': '✓', 'in_progress': '▶', 'blocked': '✗', 'pending': '○'};
    final colors = {'done': Palette.green, 'in_progress': Palette.blue, 'blocked': Palette.red, 'pending': theme.hintColor};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        CardBox(
          key: TourKeys.planAdd,
          title: tr('Add task'),
          child: Row(
            children: [
              Expanded(
                child: TextField(controller: _label, decoration: dec('Task description'), onSubmitted: (_) => _add()),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 200,
                child: boxed(
                  context,
                  Pick<int?>(value: _assignee, items: _agentItems(s, unassigned: true), onChanged: (v) => setState(() => _assignee = v)),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _add, child: Text(tr('Add'))),
            ],
          ),
        ),
        if (plan?.meta == null)
          EmptyNote(tr('No plan yet — add the first task above.'))
        else
          CardBox(
          key: TourKeys.planList,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            title: plan!.title,
            trailing: SizedBox(
              width: 220,
              child: Row(
                children: [
                  Expanded(child: UsageBar(plan.completion.toDouble())),
                  const SizedBox(width: 8),
                  Text('${plan.completion}%', style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            child: plan.items.isEmpty
                ? EmptyNote(tr('No tasks'))
                : Column(
                    children: [
                      for (final item in plan.items)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 24,
                                child: Text(
                                  icons[item.status] ?? '○',
                                  style: TextStyle(color: colors[item.status], fontWeight: FontWeight.w700),
                                ),
                              ),
                              Expanded(
                                child: HoverInk(
                                  onTap: () async {
                                    final v = await promptDialog(
                                      context,
                                      title: tr('Edit task'),
                                      sid: s.sessionId,
                                      label: 'Task',
                                      value: item.label,
                                      multiline: true,
                                    );
                                    if (v != null) await _edit(item, {'label': v});
                                  },
                                  child: Tooltip(
                                    message: tr('Click to edit'),
                                    child: Text(
                                      item.label,
                                      style: TextStyle(
                                        decoration: item.status == 'done' ? TextDecoration.lineThrough : null,
                                        color: item.status == 'done' ? theme.hintColor : null,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 130,
                                child: Pick<String>(
                                  value: item.status,
                                  items: [
                                    for (final st in ['pending', 'in_progress', 'blocked', 'done']) (st, tr(st.replaceAll('_', ' '))),
                                  ],
                                  onChanged: (v) => _edit(item, {'status': v}),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 150,
                                child: Pick<int?>(
                                  value: item.assignedToSlot,
                                  items: _agentItems(s, unassigned: true, keep: item.assignedToSlot),
                                  onChanged: (v) => _edit(item, {'slot_id': v}),
                                ),
                              ),
                              IconButton(
                                tooltip: tr('Delete task'),
                                icon: const Icon(Icons.close_rounded, size: 16),
                                onPressed: () async {
                                  final ok = await confirmDialog(
                                    context,
                                    title: tr('Delete task?'),
                                    sid: s.sessionId,
                                    message: item.label,
                                    confirmLabel: 'Delete',
                                    danger: true,
                                  );
                                  if (ok) {
                                    await app.run('Delete task', () async {
                                      await app.post('plan/delete', {'session_id': s.sessionId, 'item_id': item.id});
                                      return {'message': 'Task deleted'};
                                    });
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
      ],
    );
  }
}

// --- Knowledge ---

class KnowledgePanel extends StatefulWidget {
  const KnowledgePanel({super.key, required this.app});
  final AppController app;
  @override
  State<KnowledgePanel> createState() => _KnowledgePanelState();
}

class _KnowledgePanelState extends State<KnowledgePanel> {
  final _key = TextEditingController(), _value = TextEditingController();
  String _category = 'context';
  String? _editing;

  AppController get app => widget.app;

  void _reset() => setState(() {
    _editing = null;
    _key.clear();
    _value.clear();
    _category = 'context';
  });

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        CardBox(
          key: TourKeys.kbAdd,
          title: _editing != null ? tr('Edit "{key}"', {'key': _editing}) : tr('Add knowledge'),
          child: Column(
            children: [
              FieldRow('Key', TextField(controller: _key, readOnly: _editing != null, decoration: dec('e.g. api-auth-scheme'))),
              FieldRow(
                'Category',
                boxed(
                  context,
                  Pick<String>(
                    value: _category,
                    items: [
                      for (final c in ['decision', 'convention', 'discovery', 'blocker', 'context']) (c, tr(c)),
                    ],
                    onChanged: (v) => setState(() => _category = v ?? 'context'),
                  ),
                ),
              ),
              FieldRow('Value', TextField(controller: _value, minLines: 3, maxLines: 10, decoration: dec())),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: _reset, child: Text(tr('Clear'))),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      final sid = app.requireSid();
                      final key = _key.text.trim();
                      if (sid == null || key.isEmpty || _value.text.isEmpty) return;
                      final r = await app.run('Save knowledge', () async {
                        await app.post('knowledge/put', {'session_id': sid, 'key': key, 'value': _value.text, 'category': _category});
                        return {
                          'message': tr('Saved "{key}"', {'key': key}),
                        };
                      });
                      if (r != null) _reset();
                    },
                    child: Text(tr('Save')),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (s.knowledge.isEmpty)
          EmptyNote(tr('No knowledge entries. Agents store decisions and discoveries here.'))
        else
          CardBox(
          key: TourKeys.kbList,
            title: '${tr('Shared Knowledge')}  ${s.knowledge.length}',
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final e in s.knowledge)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: theme.dividerColor)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                children: [
                                  Text(
                                    e.key,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'Menlo', fontSize: 13),
                                  ),
                                  Badge2(tr(e.category), color: Palette.purple),
                                ],
                              ),
                              const SizedBox(height: 6),
                              RichMd(e.value, app: app),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  if (e.by != null) tr('by {name}', {'name': e.by}),
                                  timeSince(e.updatedAt),
                                ].where((x) => x.isNotEmpty).join(' · '),
                                style: TextStyle(fontSize: 11.5, color: theme.hintColor),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () => setState(() {
                            _editing = e.key;
                            _key.text = e.key;
                            _value.text = e.value;
                            _category = e.category;
                          }),
                          child: Text(tr('Edit')),
                        ),
                        const SizedBox(width: 6),
                        OutlinedButton(
                          style: AppButtons.outlinedColored(Palette.red),
                          onPressed: () async {
                            final ok = await confirmDialog(
                              context,
                              title: tr('Delete "{key}"?', {'key': e.key}),
                              sid: s.sessionId,
                              message: truncate(e.value, 300),
                              confirmLabel: 'Delete',
                              danger: true,
                            );
                            if (!ok) return;
                            await app.run('Delete knowledge', () async {
                              await app.post('knowledge/delete', {'session_id': s.sessionId, 'key': e.key});
                              return {
                                'message': tr('Deleted "{key}"', {'key': e.key}),
                              };
                            });
                            if (_editing == e.key) _reset();
                          },
                          child: Text(tr('Delete')),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

// --- Locks ---

class LocksPanel extends StatefulWidget {
  const LocksPanel({super.key, required this.app});
  final AppController app;
  @override
  State<LocksPanel> createState() => _LocksPanelState();
}

class _LocksPanelState extends State<LocksPanel> {
  final _path = TextEditingController(), _minutes = TextEditingController(text: '10'), _purpose = TextEditingController();
  final _patterns = TextEditingController();
  int? _lockAgent, _ownAgent;

  AppController get app => widget.app;

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final theme = Theme.of(context);
    final now = DateTime.now().millisecondsSinceEpoch;
    String slotLabel(int id) => s.slotById(id)?.name ?? tr('Slot {id}', {'id': id});
    final hdr = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: theme.hintColor);
    DataColumn col(String t) => DataColumn(label: Text(t.isEmpty ? '' : tr(t), style: hdr));

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        CardBox(
          key: TourKeys.lockActive,
          title: '${tr('Active Locks')}  ${s.fileLocks.length}',
          padding: EdgeInsets.zero,
          child: s.fileLocks.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(tr('No active locks'), style: TextStyle(color: theme.hintColor)),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: [col('File'), col('Held By'), col('Purpose'), col('Acquired'), col('Expires'), col('')],
                    rows: [
                      for (final l in s.fileLocks)
                        DataRow(
                          cells: [
                            DataCell(
                              HoverInk(
                                onTap: () => openFileRef(app, l.filePath),
                                child: Text(
                                  l.filePath,
                                  style: TextStyle(fontFamily: 'Menlo', fontSize: 12, color: theme.colorScheme.primary),
                                ),
                              ),
                            ),
                            DataCell(Text(slotLabel(l.heldBySlot))),
                            DataCell(Text(l.purpose, style: TextStyle(color: theme.hintColor))),
                            DataCell(Text(timeSince(l.acquiredAt))),
                            DataCell(
                              Text(
                                l.expiresAt > now ? tr('in {time}', {'time': fmtDuration(l.expiresAt - now)}) : tr('expired'),
                                style: TextStyle(color: l.expiresAt - now < 60000 ? Palette.yellow : theme.hintColor),
                              ),
                            ),
                            DataCell(
                              OutlinedButton(
                                style: AppButtons.outlinedColored(Palette.red),
                                onPressed: () async {
                                  final ok = await confirmDialog(
                                    context,
                                    title: tr('Force unlock?'),
                                    sid: s.sessionId,
                                    message: tr(
                                      '<span class="mono">{file}</span> is held by <b>{holder}</b>. Unlocking lets other agents edit it while the holder may still be writing.',
                                      {'file': l.filePath, 'holder': slotLabel(l.heldBySlot)},
                                    ).replaceAll(RegExp(r'<[^>]+>'), ''),
                                    confirmLabel: 'Force unlock',
                                    danger: true,
                                  );
                                  if (ok)
                                    await app.run('Unlock', () => app.post('files/release', {'session_id': s.sessionId, 'lock_id': l.id}));
                                },
                                child: Text(tr('Force unlock')),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
        CardBox(
          key: TourKeys.lockZones,
          title: '${tr('Ownership Zones')}  ${s.fileOwnership.length}',
          padding: EdgeInsets.zero,
          child: s.fileOwnership.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(tr('No ownership zones'), style: TextStyle(color: theme.hintColor)),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: [col('Pattern'), col('Owner'), col('Assigned By'), col('When')],
                    rows: [
                      for (final o in s.fileOwnership)
                        DataRow(
                          cells: [
                            DataCell(Text(o.pattern, style: const TextStyle(fontFamily: 'Menlo', fontSize: 12))),
                            DataCell(Text(slotLabel(o.slotId))),
                            DataCell(Text(o.assignedBy, style: TextStyle(color: theme.hintColor))),
                            DataCell(Text(timeSince(o.assignedAt))),
                          ],
                        ),
                    ],
                  ),
                ),
        ),
        CardBox(
          key: TourKeys.lockReserve,
          title: tr('Reserve a file for an agent'),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 180,
                child: boxed(
                  context,
                  Pick<int?>(
                    value: _lockAgent,
                    hint: tr('Pick an agent'),
                    items: _agentItems(s),
                    onChanged: (v) => setState(() => _lockAgent = v),
                  ),
                ),
              ),
              SizedBox(
                width: 260,
                child: TextField(controller: _path, decoration: dec('path/relative/to/project.ts')),
              ),
              SizedBox(
                width: 70,
                child: TextField(controller: _minutes, keyboardType: TextInputType.number, decoration: dec('min')),
              ),
              Text(tr('min'), style: TextStyle(fontSize: 12, color: theme.hintColor)),
              SizedBox(
                width: 200,
                child: TextField(controller: _purpose, decoration: dec('purpose (optional)')),
              ),
              FilledButton(
                onPressed: () async {
                  final sid = app.requireSid();
                  if (sid == null) return;
                  if (_lockAgent == null) return app.toast(tr('Pick an agent'), ToastKind.warn);
                  final r = await app.run(
                    'Acquire lock',
                    () => app.post('files/acquire', {
                      'session_id': sid,
                      'slot_id': _lockAgent,
                      'file_path': _path.text.trim(),
                      'minutes': num.tryParse(_minutes.text) ?? 10,
                      'purpose': _purpose.text.trim(),
                    }),
                  );
                  if (r != null) {
                    _path.clear();
                    _purpose.clear();
                  }
                },
                child: Text(tr('Acquire lock')),
              ),
            ],
          ),
        ),
        CardBox(
          key: TourKeys.lockAssign,
          title: tr('Assign ownership zone'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 180,
                    child: boxed(
                      context,
                      Pick<int?>(
                        value: _ownAgent,
                        hint: tr('Pick an agent'),
                        items: _agentItems(s),
                        onChanged: (v) => setState(() => _ownAgent = v),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 320,
                    child: TextField(controller: _patterns, decoration: dec('src/api/**, docs/*.md')),
                  ),
                  FilledButton(
                    onPressed: () async {
                      final sid = app.requireSid();
                      if (sid == null) return;
                      if (_ownAgent == null) return app.toast(tr('Pick an agent'), ToastKind.warn);
                      final patterns = _patterns.text.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
                      final r = await app.run(
                        'Assign ownership',
                        () => app.post('files/ownership', {'session_id': sid, 'slot_id': _ownAgent, 'patterns': patterns}),
                      );
                      if (r != null) _patterns.clear();
                    },
                    child: Text(tr('Assign')),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                tr('Comma-separated glob patterns. Other agents are denied locks inside the zone.'),
                style: TextStyle(fontSize: 11.5, color: theme.hintColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// --- Usage ---

const planNames = {'claude': 'Claude', 'codex': 'Codex (ChatGPT)', 'gemini': 'Gemini (Antigravity)'};

class UsagePanel extends StatefulWidget {
  const UsagePanel({super.key, required this.app});
  final AppController app;
  @override
  State<UsagePanel> createState() => _UsagePanelState();
}

class _UsagePanelState extends State<UsagePanel> {
  final _limits = {
    for (final k in ['agent_tokens', 'agent_cost_usd', 'session_tokens', 'session_cost_usd']) k: TextEditingController(),
  };
  final _guards = <String, TextEditingController>{};
  String? _sid;

  AppController get app => widget.app;

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final theme = Theme.of(context);
    if (_sid != s.sessionId) {
      _sid = s.sessionId;
      for (final e in _limits.entries) {
        e.value.text = s.limits[e.key]?.toString() ?? '';
      }
      _guards.clear();
    }
    final totalIn = s.slots.fold<int>(0, (a, x) => a + x.inputTokens);
    final totalOut = s.slots.fold<int>(0, (a, x) => a + x.outputTokens);
    final totalCache = s.slots.fold<int>(0, (a, x) => a + x.cacheReadTokens);
    final totalCost = s.slots.fold<double>(0, (a, x) => a + x.costUsd);
    final cards = [
      (fmtTokens(totalIn + totalOut), 'Tokens (input + output)', Palette.blue, s.limits['session_tokens'], totalIn + totalOut, fmtTokens),
      (fmtUsd(totalCost), 'Cost (reported by Claude)', Palette.green, s.limits['session_cost_usd'], totalCost, fmtUsd),
      (fmtTokens(totalCache), 'Cache reads', Palette.purple, null, 0, fmtTokens),
      ('${s.slots.where((x) => x.online).length}', 'Online agents', Palette.green, null, 0, fmtTokens),
      ('${s.messages.length}', 'Messages', Palette.cyan, null, 0, fmtTokens),
    ];
    final hdr = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: theme.hintColor);
    final guardrails = s.guardrails.where((g) => g.action != 'monitor' && g.adjustable).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        KeyedSubtree(key: TourKeys.usePlans, child: _PlanLimits(app: app)),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final (value, label, color, limit, used, fmt) in cards)
              Container(
                width: 190,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: theme.dividerColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color),
                    ),
                    const SizedBox(height: 2),
                    Text(tr(label), style: TextStyle(fontSize: 12, color: theme.hintColor)),
                    if (limit != null) ...[
                      const SizedBox(height: 6),
                      UsageBar(used / limit * 100),
                      Text(tr('limit {value}', {'value': fmt(limit)}), style: TextStyle(fontSize: 11, color: theme.hintColor)),
                    ],
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        CardBox(
          key: TourKeys.useAgents,
          title: tr('Usage per agent'),
          padding: EdgeInsets.zero,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 22,
              columns: [
                for (final c in ['Agent', 'Input', 'Output', 'Cache reads', 'Cost', 'Limit', ''])
                  DataColumn(
                    label: Text(c.isEmpty ? '' : tr(c), style: hdr),
                    numeric: ['Input', 'Output', 'Cache reads', 'Cost'].contains(c),
                  ),
              ],
              rows: [
                for (final slot in s.slots)
                  () {
                    final set = slot.settings;
                    final limit = set.tokenLimit > 0 ? set.tokenLimit : s.limits['agent_tokens'];
                    return DataRow(
                      cells: [
                        DataCell(
                          Row(
                            children: [
                              Avatar.slot(slot, size: 24),
                              const SizedBox(width: 8),
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(slot.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(
                                    '${agentTypeLabel(app, slot)} · ${set.model.isEmpty ? tr('default model') : set.model}${set.effort.isNotEmpty ? ' · ${set.effort}' : ''}',
                                    style: TextStyle(fontSize: 11, color: theme.hintColor),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        DataCell(Text(fmtTokens(slot.inputTokens))),
                        DataCell(Text(fmtTokens(slot.outputTokens))),
                        DataCell(Text(fmtTokens(slot.cacheReadTokens), style: TextStyle(color: theme.hintColor))),
                        DataCell(Text(slot.agentType == 'claude' ? fmtUsd(slot.costUsd) : '—')),
                        DataCell(
                          SizedBox(
                            width: 160,
                            child: limit == null
                                ? Text(tr('no limit'), style: TextStyle(color: theme.hintColor))
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      UsageBar(slot.usedTokens / limit * 100),
                                      Text(
                                        '${fmtTokens(slot.usedTokens)} / ${fmtTokens(limit)}${set.tokenLimit > 0 ? '' : tr(' (session default)')}',
                                        style: TextStyle(fontSize: 11, color: theme.hintColor),
                                      ),
                                      if (set.limitHit.isNotEmpty)
                                        Badge2(tr('paused: {reason}', {'reason': tr(set.limitHit)}), color: Palette.red),
                                    ],
                                  ),
                          ),
                        ),
                        DataCell(OutlinedButton(onPressed: () => agentAction(context, app, 'settings', slot), child: Text(tr('Settings')))),
                      ],
                    );
                  }(),
              ],
            ),
          ),
        ),
        CardBox(
          key: TourKeys.useLocks,
          title: tr('Limit locks'),
          child: Column(
            children: [
              for (final (k, label, hint) in [
                ('agent_tokens', 'Per agent · tokens', 'no limit'),
                ('agent_cost_usd', 'Per agent · cost (USD)', 'no limit (Claude only)'),
                ('session_tokens', 'Whole session · tokens', 'no limit'),
                ('session_cost_usd', 'Whole session · cost (USD)', 'no limit'),
              ])
                FieldRow(label, TextField(controller: _limits[k], keyboardType: TextInputType.number, decoration: dec(hint))),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr(
                        'An agent that reaches a limit is paused and its running turn stops. Raise the limit, then resume it. Tokens = input + output. An agent\'s own limit (Settings) overrides the per-agent limit.',
                      ),
                      style: TextStyle(fontSize: 11.5, color: theme.hintColor),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: () {
                      final sid = app.requireSid();
                      if (sid == null) return;
                      final limits = {
                        for (final e in _limits.entries) e.key: e.value.text.trim().isEmpty ? null : num.tryParse(e.value.text.trim()),
                      };
                      app.run('Limits', () => app.post('session/limits', {'session_id': sid, 'limits': limits}));
                    },
                    child: Text(tr('Save limits')),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (guardrails.isNotEmpty)
          CardBox(
          key: TourKeys.useGuard,
            title: tr('Guardrails'),
            child: Column(
              children: [
                for (final g in guardrails)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                children: [
                                  Text(tr(g.label), style: const TextStyle(fontWeight: FontWeight.w600)),
                                  if (g.overridden) Badge2(tr('overridden'), color: Palette.purple),
                                ],
                              ),
                              Text(
                                '${tr(g.description)} · ${tr('usage')} ${g.usage['current'] ?? 0}/${g.usage['limit'] ?? g.currentValue} ${tr(g.unit)}',
                                style: TextStyle(fontSize: 12, color: theme.hintColor),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.remove_rounded, size: 16),
                          onPressed: () {
                            final c = _guards[g.id] ??= TextEditingController(text: '${g.currentValue}');
                            c.text = '${((num.tryParse(c.text) ?? 0) - 1).clamp(0, double.infinity)}';
                          },
                        ),
                        SizedBox(
                          width: 70,
                          child: TextField(
                            controller: _guards[g.id] ??= TextEditingController(text: '${g.currentValue}'),
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            decoration: dec(),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_rounded, size: 16),
                          onPressed: () {
                            final c = _guards[g.id]!;
                            c.text = '${(num.tryParse(c.text) ?? 0) + 1}';
                          },
                        ),
                        FilledButton(
                          onPressed: () {
                            final sid = app.requireSid();
                            final value = num.tryParse(_guards[g.id]!.text);
                            if (sid == null || value == null) return;
                            app.run('Guardrail', () async {
                              final r = await app.post('guardrail', {
                                'session_id': sid,
                                'guardrail_id': g.id,
                                'value': value,
                                'reason': 'Adjusted via web dashboard',
                              }) as Map?;
                              return {
                                'message': tr('{name} set to {value} {unit}', {
                                  'name': tr(r?['label'] as String? ?? g.id),
                                  'value': r?['current_value'] ?? value,
                                  'unit': tr(r?['unit'] as String? ?? ''),
                                }),
                              };
                            });
                          },
                          child: Text(tr('Set')),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PlanLimits extends StatelessWidget {
  const _PlanLimits({required this.app});
  final AppController app;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = app.planUsage;
    return CardBox(
      title: tr('Plan limits'),
      trailing: OutlinedButton(
        onPressed: app.planUsageLoading ? null : () => app.loadPlanUsage(refresh: true),
        child: Text(app.planUsageLoading ? tr('Loading…') : tr('Refresh')),
      ),
      child: data == null
          ? Text(app.planUsageError != null ? tr(app.planUsageError) : tr('Loading…'), style: TextStyle(color: theme.hintColor))
          : Wrap(
              spacing: 24,
              runSpacing: 16,
              children: [
                for (final p in data)
                  SizedBox(
                    width: 300,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Avatar(name: planNames[p.provider] ?? p.provider, color: Palette.grey, size: 22, type: p.provider),
                            const SizedBox(width: 8),
                            Text(planNames[p.provider] ?? p.provider, style: const TextStyle(fontWeight: FontWeight.w700)),
                            if (p.plan != null) ...[const SizedBox(width: 6), Badge2(p.plan!, color: Palette.cyan)],
                          ],
                        ),
                        for (final w in p.windows)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: Text(tr(w.label), style: const TextStyle(fontSize: 12.5))),
                                    Text(
                                      w.usedPercent == null ? '—' : '${w.usedPercent!.round()}%',
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                UsageBar(w.usedPercent ?? 0),
                                Text(
                                  [if (w.detail != null) tr(w.detail), resetText(w.resetsAt)].where((x) => x.isNotEmpty).join(' · '),
                                  style: TextStyle(fontSize: 11, color: theme.hintColor),
                                ),
                              ],
                            ),
                          ),
                        if (p.note != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(tr(p.note), style: TextStyle(fontSize: 11.5, color: theme.hintColor)),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Top-bar gauges: one gold ring per logged-in CLI, filled to its fullest plan window.
class PlanMeter extends StatelessWidget {
  const PlanMeter({super.key, required this.app});
  final AppController app;
  @override
  Widget build(BuildContext context) {
    if (!app.planMeterOn) return const SizedBox.shrink();
    final shown = (app.planUsage ?? []).where((p) => p.ok && p.windows.isNotEmpty).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    return Pressable(
      onTap: () => app.setTab('stats'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, p) in shown.indexed) ...[
            if (i > 0) Container(width: 0.8, height: 14, margin: const EdgeInsets.symmetric(horizontal: 8), color: theme.dividerColor),
            () {
              final ws = [...p.windows.where((w) => w.usedPercent != null)]..sort((a, b) => b.usedPercent!.compareTo(a.usedPercent!));
              final v = (ws.isNotEmpty ? ws.first.usedPercent! : 0).clamp(0, 100).toDouble();
              final color = v >= 95 ? Palette.red : v >= 80 ? Palette.yellow : gold;
              return Tooltip(
                message: '${planNames[p.provider]}\n${p.windows.map((w) => '${tr(w.label)}: ${w.usedPercent == null ? '—' : '${w.usedPercent!.round()}%'}').join('\n')}',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CustomPaint(
                        painter: _GaugePainter(value: v / 100, color: color, track: theme.dividerColor),
                        child: Center(
                          child: Text(
                            const {'claude': 'C', 'codex': 'X', 'gemini': 'G'}[p.provider] ?? p.provider.characters.first.toUpperCase(),
                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text('${v.round()}%', style: TextStyle(fontSize: 12, color: v >= 80 ? color : theme.hintColor, fontWeight: FontWeight.w600, letterSpacing: 0.3)),
                  ],
                ),
              );
            }(),
          ],
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.value, required this.color, required this.track});
  final double value;
  final Color color;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: size.shortestSide / 2 - 1.2);
    canvas.drawArc(rect, 0, 6.2832, false, Paint()..color = track..style = PaintingStyle.stroke..strokeWidth = 1.6);
    canvas.drawArc(rect, -1.5708, 6.2832 * value, false, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_GaugePainter o) => o.value != value || o.color != color || o.track != track;
}
