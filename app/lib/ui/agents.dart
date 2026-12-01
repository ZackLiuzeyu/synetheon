import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'dialogs.dart';
import 'tour.dart';
import 'widgets.dart';

String agentTypeLabel(AppController app, Slot slot) {
  if (slot.agentType != 'api') return slot.agentType;
  final set = slot.settings;
  if (set.providerName.isNotEmpty) return set.providerName;
  return app.providerById(set.providerId)?.name ?? 'API';
}

List<Widget> settingsBadges(Slot slot) {
  final set = slot.settings;
  return [
    if (set.model.isNotEmpty) Badge2(set.model, color: Palette.cyan, tooltip: tr('Model')),
    if (set.approvalMode != 'bypass') Badge2(modeLabel(set.approvalMode), color: Palette.purple, tooltip: tr('Approval mode')),
    if (set.limitHit.isNotEmpty) Badge2(tr('limit reached'), color: Palette.red, tooltip: tr(set.limitHit)),
  ];
}

/// Bring an isolated agent's work into the main folder (as uncommitted changes there).
Future<void> mergeWorkspaceAction(BuildContext context, AppController app, Slot slot) async {
  final sid = app.requireSid();
  if (sid == null) return;
  final ok = await confirmDialog(
    context,
    title: tr('Merge the work of {name}?', {'name': slot.name}),
    sid: sid,
    message: tr(
      "Its changes arrive in the main project folder as uncommitted changes, for you to review and commit in Changes. Files you are editing yourself are never overwritten: the merge stops instead.",
    ),
    confirmLabel: 'Merge',
  );
  if (!ok) return;
  final r = await app.run('Merge', () => app.post('workspace/merge', {'session_id': sid, 'slot_id': slot.id}));
  if (r != null) app.showChanges(null);
}

Future<void> removeWorkspaceAction(BuildContext context, AppController app, Slot slot) async {
  final sid = app.requireSid();
  if (sid == null) return;
  final ok = await confirmDialog(
    context,
    title: tr('Delete the workspace of {name}?', {'name': slot.name}),
    sid: sid,
    message: tr('Its checkout and branch are deleted. Work that was not merged is lost.'),
    confirmLabel: 'Delete workspace',
    danger: true,
  );
  if (ok) await app.run('Delete workspace', () => app.post('workspace/remove', {'session_id': sid, 'slot_id': slot.id}));
}

Future<void> agentAction(BuildContext context, AppController app, String kind, Slot slot) async {
  final sid = app.requireSid();
  if (sid == null) return;
  final name = slot.name;
  Json b([Json extra = const {}]) => {'session_id': sid, 'slot_id': slot.id, ...extra};
  switch (kind) {
    case 'message':
      app.messageSlot(slot);
    case 'bring-online':
      await app.run('Bring online', () => app.post('agents/bring-online', b()));
    case 'take-offline':
      await app.run('Take offline', () => app.post('agents/take-offline', b()));
    case 'pause':
      await app.run('Pause', () => app.post('agents/control', b({'action': 'pause'})));
    case 'resume':
      await app.run('Resume', () => app.post('agents/control', b({'action': 'resume'})));
    case 'rename':
      final v = await promptDialog(
        context,
        title: tr('Rename {name}', {'name': name}),
        sid: sid,
        label: 'Display name',
        value: slot.displayName ?? '',
      );
      if (v != null) await app.run('Rename', () => app.post('agents/rename', b({'display_name': v})));
    case 'role':
      await roleDialog(context, app, sid, slot);
    case 'settings':
      await settingsDialog(context, app, sid, slot);
    case 'activity':
      app.showActivity(slot);
    case 'changes':
      app.showChanges(slot.id);
    case 'terminal':
      app.openTerminal(slotId: slot.id);
    case 'merge':
      await mergeWorkspaceAction(context, app, slot);
    case 'remove-workspace':
      await removeWorkspaceAction(context, app, slot);
    case 'sendback':
      await sendBackDialog(context, app, sid, slot.id);
    case 'release':
      final notApproved = slot.taskState != 'approved';
      final ok = await confirmDialog(
        context,
        title: tr('Release {name}?', {'name': name}),
        sid: sid,
        message:
            tr('Releasing tells {name} its work is complete; it disconnects once idle.', {'name': name}) +
            (notApproved
                ? '\n\n⚠ ${tr('{name} is <b>{state}</b>, not approved.', {'name': name, 'state': taskLabel(slot.taskState)}).replaceAll(RegExp(r'</?b>'), '')}'
                : ''),
        confirmLabel: 'Release',
        danger: notApproved,
      );
      if (ok) await app.run('Release', () => app.post('agents/release', b()));
    case 'remove':
      final released = slot.released;
      final ok = await confirmDialog(
        context,
        title: released ? tr('Delete "{name}" permanently?', {'name': name}) : tr('Remove {name}?', {'name': name}),
        sid: sid,
        message: released
            ? tr('This permanently removes the seat and clears this card from the board.')
            : tr(
                'Remove stops the agent now (if this dashboard runs it), marks it released and tells the team it left. Unlike <b>Release</b>, it does not wait for the agent to finish.',
              ).replaceAll(RegExp(r'</?b>'), ''),
        confirmLabel: released ? 'Delete forever' : 'Remove',
        danger: true,
      );
      if (ok) await app.run(released ? 'Delete' : 'Remove', () => app.post('agents/remove', b()));
  }
}

class AgentsPanel extends StatelessWidget {
  const AgentsPanel({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    if (s.slots.isEmpty) {
      return EmptyNote(
        tr('No agents in this session'),
        action: FilledButton(onPressed: () => addAgentDialog(context, app, s.sessionId!), child: Text(tr('+ Add Agent'))),
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final cols = (c.maxWidth / 380).floor().clamp(1, 4);
        final w = (c.maxWidth - 32 - (cols - 1) * 14) / cols;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              for (final slot in s.slots)
                SizedBox(
                  width: w,
                  child: _AgentCard(app: app, slot: slot, tour: slot == s.slots.first),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _AgentCard extends StatelessWidget {
  const _AgentCard({required this.app, required this.slot, this.tour = false});
  final AppController app;
  final Slot slot;

  /// The first card carries the guided tour's markers
  final bool tour;

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final theme = Theme.of(context);
    final archived = s.session?.status == 'archived';
    final summary = s.slotSummary(slot);
    final reviewable = slot.taskState == 'approved' || slot.taskState == 'done_pending_review';
    final limit = slot.settings.tokenLimit > 0 ? slot.settings.tokenLimit : s.limits['agent_tokens'];
    Widget btn(String label, String kind, {Color? color, bool filled = false, bool enabled = true}) {
      final style = OutlinedButton.styleFrom(
        foregroundColor: color,
        side: color == null ? null : BorderSide(color: color, width: 1.4),
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 12.5, fontWeight: FontWeight.bold),
      );
      final onPressed = enabled ? () => agentAction(context, app, kind, slot) : null;
      final key = tour ? TourKeys.agentButton(kind) : null;
      return filled
          ? FilledButton(
              key: key,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 12.5, fontWeight: FontWeight.bold),
              ),
              onPressed: onPressed,
              child: Text(tr(label)),
            )
          : OutlinedButton(key: key, style: style, onPressed: onPressed, child: Text(tr(label)));
    }

    final wsActions = slot.workspace == null
        ? <Widget>[]
        : [
            btn('Changes', 'changes'),
            if (terminalAvailable) btn('Terminal', 'terminal'),
            btn('Merge', 'merge', color: Palette.green),
            if (slot.released || !slot.online) btn('Delete workspace', 'remove-workspace', color: Palette.red),
          ];
    final actions = slot.released || archived
        ? [...wsActions, btn(slot.released ? 'Delete' : 'Remove', 'remove', color: Palette.red, enabled: !archived)]
        : [
            slot.online
                ? btn('Take offline', 'take-offline', color: Palette.yellow)
                : btn('Bring online', 'bring-online', color: Palette.green),
            btn('Message', 'message', filled: true),
            slot.paused ? btn('Resume', 'resume', color: Palette.green) : btn('Pause', 'pause', color: Palette.yellow),
            btn('Settings', 'settings'),
            btn('Activity', 'activity'),
            btn('Role', 'role'),
            btn('Rename', 'rename'),
            if (reviewable) btn('Send Back', 'sendback', color: Palette.yellow),
            btn('Release', 'release', color: slot.taskState == 'approved' ? Palette.green : null),
            ...wsActions,
            btn('Remove', 'remove', color: Palette.red),
          ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: slot.taskState == 'approved' ? Palette.green.withValues(alpha: 0.6) : theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            key: tour ? TourKeys.agentHead : null,
            children: [
              Avatar.slot(slot, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(slot.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                    Text(
                      '${slot.role ?? tr('no role')} · ${agentTypeLabel(app, slot)}',
                      style: TextStyle(fontSize: 12, color: theme.hintColor),
                    ),
                  ],
                ),
              ),
              connBadge(slot.status),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            key: tour ? TourKeys.agentBadges : null,
            spacing: 6,
            runSpacing: 6,
            children: [
              taskBadge(slot.taskState),
              if (slot.paused) Badge2(tr('paused'), color: Palette.yellow),
              if (slot.workspace != null)
                Badge2(
                  tr('own workspace'),
                  color: Palette.cyan,
                  tooltip: '${tr('Branch')}: ${slot.workspace!.branch}\n${slot.workspace!.path}',
                ),
              if (s.managedSlots.contains(slot.id))
                Badge2(tr('managed here'), color: Palette.blue, tooltip: tr('This dashboard launched and supervises the agent process')),
              ...settingsBadges(slot),
            ],
          ),
          const SizedBox(height: 8),
          Tooltip(
            key: tour ? TourKeys.agentSeat : null,
            message: tr("slot id = stable seat in the session; peer id = the running process's registration"),
            child: Text(
              tr('slot #{id} · peer {peer}', {'id': slot.id, 'peer': slot.peerId ?? '—'}),
              style: TextStyle(fontSize: 11.5, color: theme.hintColor, fontFamily: 'Menlo'),
            ),
          ),
          if (slot.usedTokens > 0 || slot.costUsd > 0) ...[
            const SizedBox(height: 4),
            Text(
              key: tour ? TourKeys.agentUsage : null,
              [
                tr('{in} in / {out} out', {'in': fmtTokens(slot.inputTokens), 'out': fmtTokens(slot.outputTokens)}),
                if (slot.costUsd > 0) fmtUsd(slot.costUsd),
                if (limit != null) tr('limit {value}', {'value': fmtTokens(limit)}),
              ].join(' · '),
              style: TextStyle(fontSize: 11.5, color: theme.hintColor),
            ),
            if (limit != null) ...[const SizedBox(height: 3), UsageBar(slot.usedTokens / limit * 100)],
          ],
          if (summary != null && summary.isNotEmpty) ...[
            const SizedBox(height: 8),
            RichMd(truncate(summary, 260), app: app, fontSize: 12.5),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: actions),
        ],
      ),
    );
  }
}

/// The right-hand team roster: online first, released last.
class TeamRoster extends StatelessWidget {
  const TeamRoster({super.key, required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final s = app.state;
    if (s?.session == null) return EmptyNote(tr('No session selected'));
    if (s!.slots.isEmpty) {
      return EmptyNote(
        tr('No agents yet'),
        action: FilledButton(onPressed: () => addAgentDialog(context, app, s.sessionId!), child: Text(tr('+ Add Agent'))),
      );
    }
    int order(Slot x) => x.released
        ? 2
        : x.online
        ? 0
        : 1;
    final slots = [...s.slots]..sort((a, b) => order(a) != order(b) ? order(a) - order(b) : a.id - b.id);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      children: [
        for (final slot in slots)
          Opacity(
            opacity: slot.released ? 0.55 : 1,
            child: Material(type: MaterialType.transparency, child: ListTile(hoverColor: AppColors.accent(context).withValues(alpha: 0.10), 
              dense: true,
              leading: Avatar.slot(
                slot,
                status: slot.paused
                    ? Palette.yellow
                    : slot.online
                    ? Palette.green
                    : Palette.grey,
              ),
              title: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: slot.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    TextSpan(
                      text: '  ${slot.role ?? ''}',
                      style: TextStyle(fontSize: 11.5, color: theme.hintColor),
                    ),
                  ],
                ),
              ),
              subtitle: Text(
                [
                  taskLabel(slot.taskState),
                  if (slot.paused) tr('paused'),
                  if (s.slotSummary(slot) case final sum? when sum.isNotEmpty) truncate(sum, 80),
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5),
              ),
              onTap: slot.released ? null : () => app.messageSlot(slot),
              trailing: GlassDropdownButton<String>(
                tooltip: tr('Actions'),
                icon: const Icon(Icons.more_horiz_rounded, size: 18),
                onSelected: (k) => agentAction(context, app, k, slot),
                items: agentMenuItems(slot),
              ),
            )),
          ),
      ],
    );
  }
}

/// The per-agent actions menu (agent list and its tests)
List<GlassDropdownItem<String>> agentMenuItems(Slot slot) {
  final live = !slot.released;
  GlassDropdownItem<String> item(String k, String label, IconData icon, {bool enabled = true, bool divider = false, bool danger = false}) =>
      GlassDropdownItem(
        value: k,
        label: tr(label),
        icon: icon,
        enabled: enabled,
        dividerBefore: divider,
        textColor: danger ? AppColors.danger : null,
      );
  return [
    item('message', 'Message', Icons.chat_bubble_outline, enabled: live),
    slot.paused
        ? item('resume', 'Resume', Icons.play_arrow_rounded, enabled: live)
        : item('pause', 'Pause', Icons.pause_rounded, enabled: live),
    item('settings', 'Settings (model, approvals, limit)', Icons.tune_rounded, enabled: live),
    item('activity', 'Show activity', Icons.timeline_rounded),
    item('role', 'Change role', Icons.badge_outlined, enabled: live),
    item('rename', 'Rename', Icons.edit_outlined, enabled: live),
    slot.online
        ? item('take-offline', 'Take offline', Icons.cloud_off_outlined, enabled: live)
        : item('bring-online', 'Bring online', Icons.cloud_outlined, enabled: live),
    item('sendback', 'Send back for revision', Icons.undo_rounded, enabled: live),
    item('release', 'Release', Icons.outbox_outlined, enabled: live, divider: true),
    item('remove', 'Remove', Icons.delete_outline, danger: true),
  ];
}
