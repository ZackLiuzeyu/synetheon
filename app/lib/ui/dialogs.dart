import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/backend.dart';
import '../core/controller.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/templates.dart';
import 'tour.dart';
import 'widgets.dart';

import 'clis_dialog.dart';
export 'clis_dialog.dart';

// --- Generic dialogs ---

/// A modal with a submit button whose async handler may throw: the error shows inline
/// and the dialog stays open, as in the web dashboard.
Future<bool> formDialog(
  BuildContext context, {
  required String title,
  String? sub,
  required Widget Function(BuildContext, StateSetter) body,
  required Future<void> Function() onSubmit,
  String submitLabel = 'OK',
  String cancelLabel = 'Cancel',
  bool danger = false,
  bool wide = false,
  bool showCancel = true,
  Future<bool> Function()? onDismiss,
}) async {
  final r = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      String? error;
      var busy = false;
      return StatefulBuilder(
        builder: (ctx, set) {
          Future<void> submit() async {
            set(() {
              busy = true;
              error = null;
            });
            try {
              await onSubmit();
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            } catch (e) {
              set(() {
                error = tr('$e'.replaceFirst('Exception: ', ''));
                busy = false;
              });
            }
          }

          Future<void> cancel() async {
            if (onDismiss != null && !await onDismiss()) return;
            if (ctx.mounted) Navigator.of(ctx).pop(false);
          }

          final scheme = Theme.of(ctx).colorScheme;
          return AlertDialog(
            titlePadding: const EdgeInsets.fromLTRB(22, 18, 12, 0),
            title: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr(title), style: AppFonts.title.copyWith(fontSize: 19, color: Theme.of(context).colorScheme.onSurface)),
                      if (sub != null)
                        Text(
                          sub,
                          style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor, fontWeight: FontWeight.normal),
                        ),
                    ],
                  ),
                ),
                IconButton(icon: const Icon(Icons.close_rounded, size: 18), onPressed: busy ? null : cancel),
              ],
            ),
            content: SizedBox(
              width: wide ? 760 : 520,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    body(ctx, set),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(error!, style: TextStyle(color: scheme.error)),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              if (showCancel) TextButton(onPressed: busy ? null : cancel, child: Text(tr(cancelLabel))),
              FilledButton(
                style: danger ? FilledButton.styleFrom(backgroundColor: scheme.error) : null,
                onPressed: busy ? null : submit,
                child: busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(tr(submitLabel)),
              ),
            ],
          );
        },
      );
    },
  );
  return r == true;
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  Widget? extra,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool danger = false,
  String? sid,
  String? typeToConfirm,
}) async {
  final typed = TextEditingController();
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 17)),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sid != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(tr('Session: {id}', {'id': sid}), style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor)),
                ),
              Text(message),
              ?extra,
              if (typeToConfirm != null) ...[
                const SizedBox(height: 12),
                Text(tr('Type {id} to confirm', {'id': typeToConfirm}), style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
                TextField(controller: typed, autofocus: true, onChanged: (_) => set(() {})),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(cancelLabel))),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error) : null,
            onPressed: typeToConfirm != null && typed.text.trim() != typeToConfirm ? null : () => Navigator.pop(ctx, true),
            child: Text(tr(confirmLabel)),
          ),
        ],
      ),
    ),
  );
  return r == true;
}

Future<String?> promptDialog(
  BuildContext context, {
  required String title,
  required String label,
  String value = '',
  bool multiline = false,
  String? sid,
}) async {
  final c = TextEditingController(text: value);
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 17)),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (sid != null) Text(tr('Session: {id}', {'id': sid}), style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor)),
            const SizedBox(height: 8),
            TextField(
              controller: c,
              autofocus: true,
              minLines: multiline ? 3 : 1,
              maxLines: multiline ? 8 : 1,
              decoration: InputDecoration(labelText: tr(label)),
              onSubmitted: multiline ? null : (v) => Navigator.pop(ctx, v.trim()),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(tr('OK'))),
      ],
    ),
  );
  return r == null || r.isEmpty ? null : r;
}

// --- Form building blocks ---

class FieldRow extends StatelessWidget {
  const FieldRow(this.label, this.child, {super.key, this.hint});
  final String label;
  final Widget child;
  final String? hint;
  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 640;
    final labelW = Padding(
      padding: const EdgeInsets.only(top: 10, right: 12),
      child: Text(tr(label), style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor)),
    );
    final field = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(hint!, style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: narrow
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [labelW, const SizedBox(height: 4), field])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 150, child: labelW),
                Expanded(child: field),
              ],
            ),
    );
  }
}

Widget sectionLabel(BuildContext context, String text, {List<Widget> trailing = const []}) => Padding(
  padding: const EdgeInsets.only(top: 14, bottom: 8),
  child: Wrap(
    spacing: 6,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        tr(text).toUpperCase(),
        style: TextStyle(fontSize: 11, letterSpacing: 0.6, fontWeight: FontWeight.w700, color: Theme.of(context).hintColor),
      ),
      ...trailing,
    ],
  ),
);

InputDecoration dec([String? hint]) => InputDecoration(hintText: hint == null ? null : tr(hint), isDense: true);

/// A text field with suggestions (the web form's `<datalist>`).
class SuggestField extends StatefulWidget {
  const SuggestField({super.key, required this.controller, required this.suggestions, this.hint, this.onChanged, this.labels = const {}});
  final TextEditingController controller;
  final List<String> suggestions;
  final String? hint;
  final ValueChanged<String>? onChanged;
  /// Shown next to a suggestion in the list (e.g. a role's Chinese name)
  final Map<String, String> labels;

  @override
  State<SuggestField> createState() => _SuggestFieldState();
}

/// A text field whose suggestions open in the app's dropdown panel (the same look as
/// GlassDropdownButton), as wide as the field.
class _SuggestFieldState extends State<SuggestField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onChanged = widget.onChanged;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, box) => RawAutocomplete<String>(
        textEditingController: widget.controller,
        focusNode: _focus,
        optionsBuilder: (v) {
          final q = v.text.toLowerCase();
          return widget.suggestions.where(
            (s) => q.isEmpty || ((s.toLowerCase().contains(q) || (widget.labels[s] ?? '').contains(q)) && s.toLowerCase() != q),
          );
        },
        fieldViewBuilder: (ctx, c, f, submit) => TextField(controller: c, focusNode: f, decoration: dec(widget.hint), onChanged: onChanged),
        optionsViewBuilder: (ctx, onSelected, options) => Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: box.maxWidth.isFinite ? box.maxWidth : 360,
                constraints: const BoxConstraints(maxHeight: 280),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.cardBackground(context, isDark: true) : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: isDark
                      ? Border.all(color: AppColors.borderColor(context, isDark: true), width: 0.8)
                      : Border.all(color: Colors.black.withValues(alpha: 0.1), width: 0.6),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.15), blurRadius: 14, offset: const Offset(0, 6))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
                      for (final o in options)
                        GlassDropdownItemWidget<String>(
                          item: GlassDropdownItem(value: o, label: widget.labels[o] != null ? '${widget.labels[o]}  ·  $o' : o),
                          isSelected: o == widget.controller.text,
                          isDark: isDark,
                          isMobile: false,
                          fontSize: 12,
                          iconSize: 14,
                          selectedColor: AppColors.primary(context),
                          defaultTextColor: isDark ? Colors.white : Colors.black87,
                          defaultIconColor: isDark ? Colors.white70 : Colors.black87,
                          onTap: () => onSelected(o),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        onSelected: (v) => onChanged?.call(v),
      ),
    );
  }
}

/// The role of an agent: one of the preset roles (each brings its own practices, completion
/// criteria and reviewer status in the backend), or a custom one typed in.
class RoleField extends StatefulWidget {
  const RoleField({super.key, required this.controller, this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  @override
  State<RoleField> createState() => _RoleFieldState();
}

class _RoleFieldState extends State<RoleField> {
  static const _custom = '\u0000custom';
  late bool _typing = widget.controller.text.trim().isNotEmpty && rolePresetOf(widget.controller.text) == null;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (_typing) {
      return Row(
        children: [
          Expanded(
            child: TextField(controller: c, autofocus: c.text.isEmpty, decoration: dec(tr('Custom role')), onChanged: widget.onChanged),
          ),
          IconButton(
            tooltip: tr('Preset roles'),
            icon: const Icon(Icons.format_list_bulleted_rounded, size: 18),
            onPressed: () => setState(() => _typing = false),
          ),
        ],
      );
    }
    final preset = rolePresetOf(c.text);
    final firstSoftware = rolePresets.firstWhere((p) => p.group == 'software').value;
    return Tooltip(
      message: preset == null ? '' : '${preset.value}\n${tr(preset.what)}${preset.reviewer ? tr(' · approves the others') : ''}',
      child: boxed(
        context,
        Pick<String>(
          value: preset?.value,
          hint: tr('Role'),
          dividerBefore: {firstSoftware, _custom},
          buttonLabel: (v) => tr(rolePresetOf(v)?.label ?? v),
          items: [
            for (final p in rolePresets) (p.value, '${tr(p.label)}  ·  ${p.value}${p.reviewer ? tr('  (reviewer)') : ''}'),
            (_custom, tr('Custom role…')),
          ],
          onChanged: (v) {
            if (v == _custom) {
              setState(() => _typing = true);
              return;
            }
            c.text = v ?? '';
            widget.onChanged?.call(c.text);
            setState(() {});
          },
        ),
      ),
    );
  }
}

class ApprovalModeChooser extends StatelessWidget {
  const ApprovalModeChooser({super.key, required this.type, required this.value, required this.onChanged});
  final String type;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in approvalModes)
          RadioListTile<String>(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: m.$1,
            // ignore: deprecated_member_use
            groupValue: value,
            // ignore: deprecated_member_use
            onChanged: unattendedType(type) && m.$1 != 'bypass' ? null : (v) => onChanged(v!),
            title: Text(tr(m.$2), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            subtitle: Text(tr(m.$3), style: const TextStyle(fontSize: 12)),
          ),
        if (unattendedType(type))
          Text(
            tr(type == 'custom'
                ? 'Other agent CLIs run unattended (their own auto-approve flag); step approvals need Claude or Codex. The project sandbox still applies.'
                : 'Gemini agents run unattended (yolo); step approvals need Claude or Codex. Their steps still show in Activity.'),
            style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor),
          ),
      ],
    );
  }
}

/// Model / effort / provider fields for one agent type.
class ModelFields extends StatelessWidget {
  const ModelFields({
    super.key,
    required this.app,
    required this.type,
    required this.model,
    required this.effort,
    required this.onEffort,
    this.provider,
    this.onProvider,
    this.lockProvider = false,
    this.onManageProviders,
    this.cli,
    this.onCli,
    this.onManageClis,
  });
  final AppController app;
  final String type;
  final TextEditingController model;
  final String effort;
  final ValueChanged<String> onEffort;
  final String? provider;
  final ValueChanged<String>? onProvider;
  final bool lockProvider;
  final VoidCallback? onManageProviders;
  /// Custom agents: the CLI profile
  final String? cli;
  final ValueChanged<String>? onCli;
  final VoidCallback? onManageClis;

  @override
  Widget build(BuildContext context) {
    final efforts = type == 'claude' && (provider ?? '').isNotEmpty ? const <String>[] : (effortOptions[type] ?? const []);
    // Only API agents and Claude (on another vendor's API) have a provider
    final p = (type == 'api' || type == 'claude') && provider != null && provider!.isNotEmpty ? app.providerById(provider!) : null;
    final c = cli != null ? app.cliById(cli!) : null;
    final hint = Theme.of(context).hintColor;
    return Column(
      children: [
        if (type == 'custom')
          FieldRow(
            'CLI',
            Row(
              children: [
                Expanded(
                  child: app.clis.isEmpty
                      ? Text(tr('No agent CLI configured'), style: TextStyle(color: hint))
                      : boxed(
                          context,
                          Pick<String>(
                            value: cli,
                            items: [
                              for (final x in app.clis)
                                (x.id, '${x.name}${x.vendor.isNotEmpty ? ' · ${x.vendor}' : ''}${x.installed ? '' : tr(' (not installed)')}'),
                            ],
                            onChanged: lockProvider ? null : (v) => onCli?.call(v ?? ''),
                          ),
                        ),
                ),
                if (!lockProvider && onManageClis != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: onManageClis, child: Text(tr('Manage CLIs…'))),
                ],
              ],
            ),
            hint: c == null
                ? null
                : !c.installed
                ? tr('Not installed. Install: {cmd}', {'cmd': c.install.isEmpty ? c.command : c.install})
                : tr('Runs one turn per message (it ends its turn and is started again when a message arrives).'),
          ),
        if (type == 'claude' && onProvider != null)
          FieldRow(
            'Model source',
            Row(
              children: [
                Expanded(
                  child: boxed(
                    context,
                    Pick<String>(
                      value: provider ?? '',
                      items: [
                        ('', tr('Anthropic (your Claude login)')),
                        for (final x in app.claudeProviders) (x.id, x.name),
                      ],
                      onChanged: lockProvider ? null : (v) => onProvider?.call(v ?? ''),
                    ),
                  ),
                ),
                if (!lockProvider && onManageProviders != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: onManageProviders, child: Text(tr('Manage providers…'))),
                ],
              ],
            ),
            hint: p == null
                ? tr('Or run Claude Code on DeepSeek, Kimi, GLM, Qwen, MiniMax… (a model provider with an Anthropic-compatible URL).')
                : tr('Claude Code with its own tools, on {name}\'s models.', {'name': p.name}),
          ),
        if (type == 'api')
          FieldRow(
            'Provider',
            Row(
              children: [
                Expanded(
                  child: app.providers.isEmpty
                      ? Text(tr('No API provider yet'), style: TextStyle(color: Theme.of(context).hintColor))
                      : boxed(
                          context,
                          Pick<String>(
                            value: provider,
                            items: [for (final p in app.providers) (p.id, p.name)],
                            onChanged: lockProvider ? null : (v) => onProvider?.call(v ?? ''),
                          ),
                        ),
                ),
                if (!lockProvider && onManageProviders != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: onManageProviders, child: Text(tr('Manage providers…'))),
                ],
              ],
            ),
          ),
        FieldRow(
          'Model',
          SuggestField(
            controller: model,
            suggestions: type == 'api' || p != null
                ? (p?.models ?? const [])
                : type == 'custom'
                ? (c?.models ?? const [])
                : (modelSuggestions[type] ?? const []),
            hint: type == 'api' || p != null ? (p?.defaultModel.isNotEmpty == true ? p!.defaultModel : 'model name') : 'default',
          ),
          hint: type == 'custom'
              ? tr('Passed to the CLI as its model option. Applies when the agent next starts.')
              : type == 'api'
              ? tr('Applies to a running agent from its next step.')
              : tr('An alias (opus, sonnet…) or a full model name.') +
                    (unattendedType(type) ? tr(' Applies when the agent next starts.') : tr(' Applies to a running agent within seconds.')),
        ),
        FieldRow(
          'Effort',
          efforts.isEmpty
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(tr('not available for this agent'), style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
                )
              : boxed(
                  context,
                  Pick<String>(
                    value: effort,
                    items: [('', tr('default')), for (final e in efforts) (e, tr(e))],
                    onChanged: (v) => onEffort(v ?? ''),
                  ),
                ),
        ),
      ],
    );
  }
}

// --- Agent dialogs ---

Future<void> settingsDialog(BuildContext context, AppController app, String sid, Slot slot) async {
  await app.loadProviders();
  if (slot.agentType == 'custom') await app.loadClis();
  final set = slot.settings;
  final model = TextEditingController(text: set.model);
  final limit = TextEditingController(text: set.tokenLimit > 0 ? '${set.tokenLimit}' : '');
  var effort = set.effort;
  var mode = set.approvalMode;
  final sessionLimit = app.state?.limits['agent_tokens'];
  if (!context.mounted) return;
  await formDialog(
    context,
    title: tr('Settings · {name}', {'name': slot.name}),
    sub: '$sid · ${slot.agentType}',
    submitLabel: 'Save',
    body: (ctx, update) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ModelFields(
          app: app,
          type: slot.agentType,
          model: model,
          effort: effort,
          onEffort: (v) => update(() => effort = v),
          provider: set.providerId,
          // Shown, not changed: the model source and the CLI are fixed when the agent is created
          onProvider: slot.agentType == 'claude' ? (_) {} : null,
          cli: set.cliId,
          lockProvider: true,
        ),
        FieldRow(
          'Token limit',
          TextField(
            controller: limit,
            keyboardType: TextInputType.number,
            decoration: dec(sessionLimit != null ? tr('session default {value}', {'value': sessionLimit}) : 'no limit'),
          ),
          hint: tr('Input + output tokens. When reached the agent is paused and its turn stops. Used so far: {used}.', {
            'used': fmtTokens(slot.usedTokens),
          }),
        ),
        sectionLabel(ctx, 'Approvals'),
        ApprovalModeChooser(type: slot.agentType, value: mode, onChanged: (v) => update(() => mode = v)),
      ],
    ),
    onSubmit: () async {
      final r = await app.post('agents/settings', {
        'session_id': sid,
        'slot_id': slot.id,
        'model': model.text.trim(),
        'approval_mode': mode,
        'token_limit': limit.text.trim().isEmpty ? null : num.tryParse(limit.text.trim()),
        if ((effortOptions[slot.agentType] ?? const []).isNotEmpty) 'effort': effort,
      });
      app.toast(tr((r as Map?)?['message'] as String? ?? 'Saved'), ToastKind.ok);
    },
  );
}

Future<void> roleDialog(BuildContext context, AppController app, String sid, Slot slot) async {
  final role = TextEditingController(text: slot.role ?? '');
  final desc = TextEditingController(text: slot.roleDescription ?? '');
  await formDialog(
    context,
    title: tr('Change role of {name}', {'name': slot.name}),
    sub: sid,
    submitLabel: 'Assign role',
    body: (ctx, _) => Column(
      children: [
        FieldRow('Role', RoleField(controller: role)),
        FieldRow('Description', TextField(controller: desc, minLines: 3, maxLines: 6, decoration: dec())),
        Text(
          tr(
            'The agent receives a role_assignment message. Roles containing review, QA, test or lead count as reviewers in the approval flow.',
          ),
          style: TextStyle(fontSize: 11.5, color: Theme.of(ctx).hintColor),
        ),
      ],
    ),
    onSubmit: () async {
      final r = await app.post('agents/role', {
        'session_id': sid,
        'slot_id': slot.id,
        'role': role.text.trim(),
        'role_description': desc.text.trim(),
      });
      app.toast(tr((r as Map?)?['message'] as String? ?? 'Role assigned'), ToastKind.ok);
    },
  );
}

Future<void> sendBackDialog(BuildContext context, AppController app, String sid, int? slotId) async {
  final candidates = app.state?.liveSlots ?? [];
  if (candidates.isEmpty) return;
  final workers = candidates.where((s) => !s.isReviewer).map((s) => s.id).toList();
  final selected = <int>{
    if (slotId != null) slotId else ...(workers.isNotEmpty ? workers : [candidates.first.id]),
  };
  final roles = {for (final s in candidates) s.id: s.role ?? ''};
  final feedback = {for (final s in candidates) s.id: TextEditingController()};
  final presets = [
    ('', tr('Keep current role')),
    ('Worker', tr('Worker (writes and builds)')),
    ('Code Reviewer', tr('Code Reviewer (code and science review)')),
    ('Reviewer', tr('Reviewer (peer review)')),
    ('QA Engineer', tr('QA Engineer (verification)')),
  ];
  await formDialog(
    context,
    title: 'Send back for revision',
    sub: sid,
    submitLabel: 'Send back selected',
    danger: true,
    wide: true,
    body: (ctx, update) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(tr('Select agents to send back, update their roles, and assign new tasks:'), style: const TextStyle(fontSize: 13)),
            OutlinedButton(onPressed: () => update(() => selected.addAll(candidates.map((s) => s.id))), child: Text(tr('Select all'))),
            OutlinedButton(
              onPressed: () => update(
                () => selected
                  ..clear()
                  ..addAll(workers),
              ),
              child: Text(tr('Workers only')),
            ),
            OutlinedButton(onPressed: () => update(selected.clear), child: Text(tr('Clear'))),
          ],
        ),
        const SizedBox(height: 12),
        for (final slot in candidates)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              border: Border.all(color: selected.contains(slot.id) ? Theme.of(ctx).colorScheme.primary : Theme.of(ctx).dividerColor),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Checkbox(
                      value: selected.contains(slot.id),
                      onChanged: (v) => update(() => v == true ? selected.add(slot.id) : selected.remove(slot.id)),
                    ),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: slot.name,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            TextSpan(
                              text: '  (${slot.role ?? tr('no role')} · ${slot.agentType})',
                              style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                    taskBadge(slot.taskState),
                  ],
                ),
                if (selected.contains(slot.id)) ...[
                  const Divider(),
                  FieldRow(
                    'Role',
                    boxed(
                      ctx,
                      Pick<String>(
                        value: presets.any((p) => p.$1 == roles[slot.id]) ? roles[slot.id] : '',
                        items: presets,
                        onChanged: (v) => update(() => roles[slot.id] = v ?? ''),
                      ),
                    ),
                  ),
                  TextField(
                    controller: feedback[slot.id],
                    minLines: 3,
                    maxLines: 6,
                    decoration: InputDecoration(
                      labelText: tr('Task instructions / Feedback'),
                      hintText: tr('What should this agent do? (e.g. Focus on revising innovation points...)'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        Text(
          tr('Unselected agents remain unchanged. Selected agents are moved to <b>addressing feedback</b> and immediately awakened.')
              .replaceAll(RegExp(r'</?b>'), ''),
          style: TextStyle(fontSize: 11.5, color: Theme.of(ctx).hintColor),
        ),
      ],
    ),
    onSubmit: () async {
      if (selected.isEmpty) throw Exception(tr('Please select at least one agent to send back'));
      final assignments = <Json>[];
      for (final slot in candidates.where((s) => selected.contains(s.id))) {
        final f = feedback[slot.id]!.text.trim();
        if (f.isEmpty) throw Exception(tr('Please write instructions for {name}', {'name': slot.name}));
        final role = roles[slot.id] ?? '';
        assignments.add({'slot_id': slot.id, if (role.isNotEmpty) 'role': role, 'feedback': f});
      }
      final r = await app.post('agents/batch-sendback', {'session_id': sid, 'assignments': assignments});
      app.toast(tr((r as Map?)?['message'] as String? ?? 'Sent back'), ToastKind.ok);
    },
  );
}

List<(String, String)> typeItems(Map<String, bool> avail) => [
  for (final t in agentTypes) (t, agentTypeName(t) + (avail[t] == false ? tr(t == 'api' ? ' (add a provider)' : ' (not installed)') : '')),
];

Future<void> addAgentDialog(BuildContext context, AppController app, String sid, {String? presetType}) async {
  final avail = await app.availability();
  await app.loadProviders();
  await app.loadClis();
  if (!context.mounted) return;
  var type = presetType ?? agentTypes.firstWhere((t) => avail[t] != false, orElse: () => 'claude');
  final name = TextEditingController(), role = TextEditingController(), desc = TextEditingController();
  final task = TextEditingController(), own = TextEditingController(), model = TextEditingController();
  var effort = '';
  var mode = 'bypass';
  var isolated = false;
  var provider = app.providers.isNotEmpty ? app.providers.first.id : '';
  var claudeProvider = '';
  var cli = app.defaultCli;
  await formDialog(
    context,
    title: 'Add agent',
    sub: sid,
    submitLabel: 'Launch Agent',
    body: (ctx, update) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(
          'Agent type',
          boxed(
            ctx,
            Pick<String>(
              value: type,
              items: typeItems(avail),
              onChanged: (v) => update(() {
                type = v ?? type;
                effort = '';
                if (unattendedType(type)) mode = 'bypass';
              }),
            ),
          ),
        ),
        FieldRow('Name', TextField(controller: name, autofocus: true, decoration: dec('e.g. Codex Reviewer'))),
        FieldRow('Role', RoleField(controller: role)),
        FieldRow(
          'Role description',
          TextField(controller: desc, minLines: 2, maxLines: 4, decoration: dec('Expertise, platform, constraints (optional)')),
        ),
        FieldRow(
          'Task / instruction',
          TextField(controller: task, minLines: 4, maxLines: 10, decoration: dec('What should this agent do first?')),
        ),
        FieldRow('File ownership', TextField(controller: own, decoration: dec('optional: src/api/**, tests/**'))),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: isolated,
          onChanged: (v) => update(() => isolated = v ?? false),
          title: Text(tr('Own workspace (git worktree)'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          subtitle: Text(
            tr(
              'Works in its own copy on its own branch, so parallel agents never overwrite each other; you merge its work. Needs a git repository with a commit.',
            ),
            style: const TextStyle(fontSize: 12),
          ),
        ),
        sectionLabel(ctx, 'Model & approvals'),
        ModelFields(
          app: app,
          type: type,
          model: model,
          effort: effort,
          onEffort: (v) => update(() => effort = v),
          provider: type == 'claude' ? claudeProvider : provider,
          onProvider: (v) => update(() => type == 'claude' ? claudeProvider = v : provider = v),
          onManageProviders: () async {
            await providersDialog(ctx, app);
            update(() {
              if (provider.isEmpty && app.providers.isNotEmpty) provider = app.providers.first.id;
            });
          },
          cli: cli,
          onCli: (v) => update(() => cli = v),
          onManageClis: () async {
            await clisDialog(ctx, app);
            update(() {
              if (app.cliById(cli) == null) cli = app.defaultCli;
            });
          },
        ),
        ApprovalModeChooser(type: type, value: mode, onChanged: (v) => update(() => mode = v)),
        Text(
          tr('The agent runs under this dashboard (keep it open). Launching takes 15–60s before it connects.'),
          style: TextStyle(fontSize: 11.5, color: Theme.of(ctx).hintColor),
        ),
      ],
    ),
    onSubmit: () async {
      if (name.text.trim().isEmpty || role.text.trim().isEmpty || task.text.trim().isEmpty) {
        throw Exception(tr('Name, role and task are required'));
      }
      if (type == 'api' && provider.isEmpty) throw Exception(tr('Add an API provider first (Manage providers…)'));
      if (type == 'custom') {
        final c = app.cliById(cli);
        if (c == null) throw Exception(tr('Pick which CLI to run (Manage CLIs…)'));
        if (!c.installed) throw Exception(tr('{name} is not installed. Install: {cmd}', {'name': c.name, 'cmd': c.install.isEmpty ? c.command : c.install}));
      } else if (type != 'api' && avail[type] == false) {
        throw Exception(tr('{type} CLI is not installed on this machine', {'type': type}));
      }
      final r = await app.post('agents/add', {
        'session_id': sid,
        'agent_type': type,
        'name': name.text.trim(),
        'role': role.text.trim(),
        'role_description': desc.text.trim(),
        'initial_task': task.text.trim(),
        'file_ownership': own.text.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList(),
        'model': model.text.trim(),
        'approval_mode': mode,
        if (effort.isNotEmpty) 'effort': effort,
        if (type == 'api') 'provider': provider,
        if (type == 'claude' && claudeProvider.isNotEmpty) 'provider': claudeProvider,
        if (type == 'custom') 'cli': cli,
        if (isolated) 'isolated': true,
      });
      app.toast(tr((r as Map?)?['message'] as String? ?? 'Agent launched'), ToastKind.ok);
    },
  );
}

Future<void> newSessionDialog(BuildContext context, AppController app) async {
  final name = TextEditingController(), dir = TextEditingController();
  await formDialog(
    context,
    title: 'New empty session',
    submitLabel: 'Create session',
    body: (ctx, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow('Session name', TextField(controller: name, autofocus: true, decoration: dec())),
        FieldRow('Project directory', DirField(app: app, controller: dir)),
        Text(
          tr(
            'Like <span class="mono">multiagents session create</span>: writes .multiagents/session.json into the directory. Add agents afterwards, or use <b>New Team</b> to launch a whole team.',
          ).replaceAll(RegExp(r'<[^>]+>'), ''),
          style: TextStyle(fontSize: 11.5, color: Theme.of(ctx).hintColor),
        ),
      ],
    ),
    onSubmit: () async {
      final r = await app.post('session/create', {'name': name.text.trim(), 'project_dir': dir.text.trim()});
      app.toast(tr('Session "{id}" created', {'id': (r as Map?)?['id']}), ToastKind.ok);
    },
  );
}

/// A path field with a native folder picker where the server is this machine.
class DirField extends StatelessWidget {
  const DirField({super.key, required this.app, required this.controller, this.onChanged});
  final AppController app;
  final TextEditingController controller;
  final VoidCallback? onChanged;

  bool get _canPick =>
      !kIsWeb &&
      app.mode == ConnMode.local &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: TextField(
          controller: controller,
          decoration: dec('/absolute/path/to/project (created if missing)'),
          onChanged: (_) => onChanged?.call(),
        ),
      ),
      if (_canPick) ...[
        const SizedBox(width: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.folder_open_outlined, size: 16),
          label: Text(tr('Choose…')),
          onPressed: () async {
            final d = await getDirectoryPath(confirmButtonText: tr('Pick a folder'));
            if (d != null) {
              controller.text = d;
              onChanged?.call();
            }
          },
        ),
      ],
    ],
  );
}

class _TeamAgent {
  _TeamAgent({
    this.type = 'claude',
    String name = '',
    String role = '',
    String model = '',
    this.mode = 'bypass',
    String task = '',
    this.provider = '',
    this.cli = '',
  }) : name = TextEditingController(text: name),
       role = TextEditingController(text: role),
       model = TextEditingController(text: model),
       task = TextEditingController(text: task);
  String type;
  String mode;
  /// api: the API provider; claude: an Anthropic-compatible provider ('' = Anthropic itself)
  String provider;
  /// custom: the CLI profile
  String cli;
  bool isolated = false;
  final TextEditingController name, role, model, task;

  Json toDraft() => {
    'agent_type': type,
    'provider': provider,
    'cli': cli,
    'name': name.text,
    'role': role.text,
    'model': model.text,
    'approval_mode': mode,
    'initial_task': task.text,
  };

  static _TeamAgent fromDraft(Json d) => _TeamAgent(
    type: d['agent_type'] as String? ?? 'claude',
    name: d['name'] as String? ?? '',
    role: d['role'] as String? ?? '',
    model: d['model'] as String? ?? '',
    mode: d['approval_mode'] as String? ?? 'bypass',
    task: d['initial_task'] as String? ?? '',
    provider: d['provider'] as String? ?? '',
    cli: d['cli'] as String? ?? '',
  );
}

const _defaultPreset = 'Research + Analysis + Review';
const _defaultSkills = ['medical-paper', 'bioinformatics-analysis'];
const _teamPresets = {
  // The default: Codex researches, Gemini (high volume) analyses, Claude reviews both
  _defaultPreset: [
    ('codex', '调研', 'Literature Researcher'),
    ('gemini', '分析', 'Bioinformatics Analyst'),
    ('claude', '审核', 'Chief Editor (Reviewer)'),
  ],
  'Worker + Reviewer': [('gemini', 'Antigravity Worker', 'Software Engineer'), ('claude', 'Claude Reviewer', 'Code Reviewer')],
  'Engineer + Reviewer + QA': [
    ('claude', 'Engineer', 'Software Engineer'),
    ('codex', 'Reviewer', 'Code Reviewer'),
    ('gemini', 'QA', 'QA Engineer'),
  ],
};

Future<void> newTeamDialog(BuildContext context, AppController app) async {
  final avail = await app.availability();
  await app.loadProviders();
  await app.loadClis();
  if (!context.mounted) return;
  final fallback = agentTypes.firstWhere((t) => avail[t] != false, orElse: () => 'claude');
  String pick(String t) => avail[t] == false ? fallback : t;
  List<_TeamAgent> preset(String name) => [for (final p in _teamPresets[name]!) _TeamAgent(type: pick(p.$1), name: p.$2, role: p.$3)];

  const draftKey = 'new-team';
  Json? draft;
  try {
    final raw = app.draft(draftKey);
    if (raw != null) draft = (jsonDecode(raw) as Map).cast();
  } catch (_) {}
  var hasDraft = draft != null;

  final dir = TextEditingController(text: draft?['dir'] as String? ?? '');
  final name = TextEditingController(text: draft?['name'] as String? ?? '');
  final goal = TextEditingController(text: draft?['goal'] as String? ?? '');
  final plan = TextEditingController(text: draft?['plan'] as String? ?? '');
  var wfApproval = draft?['wf_approval'] as bool? ?? true;
  var wfFeedback = draft?['wf_feedback'] as bool? ?? true;
  var wfHuman = draft?['wf_human'] as bool? ?? true;
  var wfConfine = draft?['wf_confine'] as bool? ?? true;
  // Compute on a server over SSH (backend shared/remote.ts): a Host from ~/.ssh/config
  var remoteHost = draft?['remote_host'] as String? ?? '';
  var sshHosts = <String>[];
  String? remoteTest;
  var remoteTesting = false;
  try {
    sshHosts = [for (final h in ((await app.post('remote/hosts', {})) as Map)['hosts'] as List? ?? const []) '$h'];
  } catch (_) {}
  final skills = <String>{for (final x in (draft?['skills'] as List? ?? const [])) '$x'};
  var goalHint = 'What should the team achieve?';
  var skillList = <Map<String, dynamic>>[];
  try {
    skillList = [for (final x in (await app.post('skills/list', {})) as List) (x as Map).cast<String, dynamic>()];
  } catch (_) {}
  if (!context.mounted) return;
  final draftAgents = draft?['agents'] as List?;
  var agents = draftAgents != null && draftAgents.isNotEmpty
      ? [for (final a in draftAgents) _TeamAgent.fromDraft((a as Map).cast())]
      : preset(_defaultPreset);
  var template = draft?['template'] as String? ?? (draftAgents != null && draftAgents.isNotEmpty ? '' : 'p:$_defaultPreset');
  // The default research team works by the writing and analysis skills (figure and manuscript rules, assemble_figure.R)
  void defaultSkills() => skills
    ..clear()
    ..addAll(_defaultSkills.where((n) => skillList.any((x) => x['name'] == n)));
  if (draft == null && template == 'p:$_defaultPreset') defaultSkills();

  Json collect() => {
    'dir': dir.text,
    'name': name.text,
    'goal': goal.text,
    'plan': plan.text,
    'wf_approval': wfApproval,
    'wf_feedback': wfFeedback,
    'wf_human': wfHuman,
    'wf_confine': wfConfine,
    'remote_host': remoteHost,
    'skills': skills.toList(),
    'agents': [for (final a in agents) a.toDraft()],
    'template': template,
  };
  bool hasContent() =>
      dir.text.isNotEmpty ||
      name.text.isNotEmpty ||
      goal.text.isNotEmpty ||
      plan.text.isNotEmpty ||
      agents.any((a) => a.name.text.isNotEmpty || a.role.text.isNotEmpty || a.task.text.isNotEmpty);
  void saveDraft() {
    if (hasContent()) app.saveDraft(draftKey, jsonEncode(collect()));
  }

  final allModels = modelSuggestions.values.expand((m) => m).toList();

  await formDialog(
    context,
    title: 'New team',
    submitLabel: 'Start Team',
    wide: true,
    onDismiss: () async {
      if (!hasContent()) return true;
      final keep = await confirmDialog(
        context,
        title: tr('Save draft?'),
        message: tr('Would you like to keep your changes as a draft for next time?'),
        confirmLabel: 'Save draft',
        cancelLabel: 'Discard',
      );
      if (keep) {
        app.saveDraft(draftKey, jsonEncode(collect()));
        app.toast(tr('Draft saved'));
      } else {
        app.saveDraft(draftKey, '');
      }
      return true;
    },
    body: (ctx, update) {
      void changed() => saveDraft();
      Widget agentRow(_TeamAgent a) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(ctx).dividerColor),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Row(
              children: [
                SizedBox(
                  width: 190,
                  child: boxed(
                    ctx,
                    Pick<String>(
                      value: a.type,
                      items: typeItems(avail),
                      onChanged: (v) => update(() {
                        a.type = v ?? a.type;
                        if (a.type == 'api' && a.provider.isEmpty && app.providers.isNotEmpty) {
                          a.provider = app.providers.first.id;
                        }
                        // A Claude agent starts on Anthropic; an API agent's provider is not one Claude can use
                        if (a.type == 'claude' && app.providerById(a.provider)?.anthropicBaseUrl.isEmpty != false) a.provider = '';
                        if (a.type == 'custom' && app.cliById(a.cli) == null) a.cli = app.defaultCli;
                        changed();
                      }),
                    ),
                  ),
                ),
                if (a.type == 'api') ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 140,
                    child: boxed(
                      ctx,
                      Pick<String>(
                        value: a.provider,
                        hint: tr('Provider'),
                        items: [for (final p in app.providers) (p.id, p.name)],
                        onChanged: (v) => update(() {
                          a.provider = v ?? '';
                          changed();
                        }),
                      ),
                    ),
                  ),
                ],
                if (a.type == 'claude' && app.claudeProviders.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 140,
                    child: Tooltip(
                      message: tr('Model source'),
                      child: boxed(
                        ctx,
                        Pick<String>(
                          value: a.provider,
                          items: [('', 'Anthropic'), for (final p in app.claudeProviders) (p.id, p.name)],
                          onChanged: (v) => update(() {
                            a.provider = v ?? '';
                            changed();
                          }),
                        ),
                      ),
                    ),
                  ),
                ],
                if (a.type == 'custom') ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 160,
                    child: boxed(
                      ctx,
                      Pick<String>(
                        value: app.cliById(a.cli) == null ? null : a.cli,
                        hint: 'CLI',
                        items: [for (final c in app.clis) (c.id, c.name + (c.installed ? '' : tr(' (not installed)')))],
                        onChanged: (v) => update(() {
                          a.cli = v ?? '';
                          changed();
                        }),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(controller: a.name, decoration: dec('Name'), onChanged: (_) => changed()),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RoleField(controller: a.role, onChanged: (_) => update(changed)),
                ),
                IconButton(
                  tooltip: tr('Remove'),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => update(() {
                    agents.remove(a);
                    changed();
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SuggestField(
                    controller: a.model,
                    suggestions: a.type == 'api' || (a.type == 'claude' && a.provider.isNotEmpty)
                        ? (app.providerById(a.provider)?.models ?? const [])
                        : a.type == 'custom'
                        ? (app.cliById(a.cli)?.models ?? const [])
                        : (modelSuggestions[a.type] ?? allModels),
                    hint: a.type == 'api' || (a.type == 'claude' && a.provider.isNotEmpty)
                        ? (app.providerById(a.provider)?.defaultModel.isNotEmpty == true
                              ? app.providerById(a.provider)!.defaultModel
                              : 'model name')
                        : 'model (default)',
                    onChanged: (_) => changed(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message: tr("Who approves this agent's steps"),
                    child: boxed(
                      ctx,
                      Pick<String>(
                        value: unattendedType(a.type) ? 'bypass' : a.mode,
                        items: [for (final m in approvalModes) (m.$1, tr(m.$2))],
                        onChanged: unattendedType(a.type)
                            ? null
                            : (v) => update(() {
                                a.mode = v ?? 'bypass';
                                changed();
                              }),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: a.task,
              minLines: 2,
              maxLines: 5,
              decoration: dec('Agent-specific task (optional — the team goal is shared with everyone)'),
              onChanged: (_) => changed(),
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: a.isolated,
              onChanged: (v) => update(() {
                a.isolated = v ?? false;
                changed();
              }),
              title: Text(tr('Own workspace (git worktree)'), style: const TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasDraft)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Expanded(child: Text('💾 ${tr('Draft restored from cache')}', style: const TextStyle(fontSize: 12.5))),
                  TextButton(
                    onPressed: () => update(() {
                      app.saveDraft(draftKey, '');
                      dir.clear();
                      name.clear();
                      goal.clear();
                      plan.clear();
                      wfApproval = wfFeedback = wfHuman = wfConfine = true;
                      skills.clear();
                      agents = preset('Worker + Reviewer');
                      hasDraft = false;
                      app.toast(tr('Draft cleared'));
                    }),
                    child: Text(tr('Clear draft')),
                  ),
                ],
              ),
            ),
          sectionLabel(ctx, 'Project'),
          FieldRow('Working directory', DirField(app: app, controller: dir, onChanged: changed)),
          FieldRow(
            'Session name',
            TextField(controller: name, decoration: dec('e.g. 食物过敏论文 / Manuscript Revision'), onChanged: (_) => changed()),
          ),
          FieldRow(
            'Team goal / prompt',
            TextField(controller: goal, minLines: 3, maxLines: 8, decoration: dec(goalHint), onChanged: (_) => changed()),
          ),
          FieldRow(
            'Team template',
            boxed(
              ctx,
              Pick<String>(
                value: template,
                dividerBefore: {'r:0', 'p:${_teamPresets.keys.elementAt(1)}', ''},
                items: [
                  ('p:$_defaultPreset', tr(_defaultPreset)),
                  for (final (i, t) in researchTemplates.indexed) ('r:$i', t.title),
                  for (final p in _teamPresets.keys.skip(1)) ('p:$p', tr(p)),
                  ('', tr('No template (set the agents yourself)')),
                ],
                onChanged: (v) => update(() {
                  template = v ?? '';
                  if (template.startsWith('r:')) {
                    final t = researchTemplates[int.parse(template.substring(2))];
                    agents = [for (final a in t.agents) _TeamAgent(type: pick(a.type), name: a.name, role: a.role, task: a.task)];
                    plan.text = t.plan.join('\n');
                    skills
                      ..clear()
                      ..addAll(t.skills.where((n) => skillList.any((x) => x['name'] == n)));
                    wfApproval = wfFeedback = wfHuman = wfConfine = true;
                    goalHint = t.goalHint;
                    if (name.text.trim().isEmpty) name.text = t.title;
                  } else if (template.startsWith('p:')) {
                    agents = preset(template.substring(2));
                    if (template == 'p:$_defaultPreset') defaultSkills();
                  }
                  changed();
                }),
              ),
            ),
            hint: agents.isEmpty
                ? null
                : [for (final a in agents) '${agentShortName(a.type)} ${a.name.text.isEmpty ? tr(rolePresetOf(a.role.text)?.label ?? a.role.text) : a.name.text}'].join('  ·  '),
          ),
          sectionLabel(ctx, 'Agents'),
          for (final a in agents) agentRow(a),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => update(() {
                  agents.add(_TeamAgent(type: fallback));
                  changed();
                }),
                child: Text(tr('+ Add agent')),
              ),
              OutlinedButton(
                onPressed: () async {
                  await providersDialog(ctx, app);
                  update(() {});
                },
                child: Text(tr('Manage providers…')),
              ),
            ],
          ),
          sectionLabel(ctx, 'Plan (optional)'),
          TextField(
            controller: plan,
            minLines: 3,
            maxLines: 8,
            decoration: dec(
              'One task per line. Prefix with an agent name and a colon to assign it, e.g. "Claude Reviewer: Review the API"',
            ),
            onChanged: (_) => changed(),
          ),
          if (skillList.isNotEmpty) ...[
            sectionLabel(ctx, 'Skills'),
            for (final sk in skillList)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: skills.contains(sk['name']),
                onChanged: (v) => update(() {
                  v == true ? skills.add('${sk['name']}') : skills.remove(sk['name']);
                  changed();
                }),
                title: Text('${sk['name']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text('${sk['description']}', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ),
          ],
          sectionLabel(ctx, 'Workflow'),
          for (final (value, title, desc, setter) in [
            (
              wfApproval,
              'Require reviewer approval',
              'Work counts as finished only after an explicit approve.',
              (bool v) => wfApproval = v,
            ),
            (
              wfFeedback,
              'Require actionable feedback before revision',
              'Reviewers must say concretely what to change.',
              (bool v) => wfFeedback = v,
            ),
            (
              wfHuman,
              'Pause for human approval before release',
              'Human gate: once everything is approved the session waits for you (Approve & Release / Send back) instead of ending itself.',
              (bool v) => wfHuman = v,
            ),
            (
              wfConfine,
              'Keep agents inside the project folder',
              'Project sandbox: reading or writing outside the working directory needs your approval; Gemini agents are blocked from writing outside it.',
              (bool v) => wfConfine = v,
            ),
          ])
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: value,
              onChanged: (v) => update(() {
                setter(v ?? false);
                changed();
              }),
              title: Text(tr(title), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: Text(tr(desc), style: const TextStyle(fontSize: 12)),
            ),
          if (sshHosts.isNotEmpty) ...[
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: remoteHost.isNotEmpty,
              onChanged: (v) => update(() {
                remoteHost = v == true ? sshHosts.first : '';
                remoteTest = null;
                changed();
              }),
              title: Text(tr('Compute on a server (SSH)'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: Text(
                tr('Data downloads and analyses run on the server (more cores and memory, and its network); scripts stay in the project, results and figures come back. Uses a Host from ~/.ssh/config with key login.'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            if (remoteHost.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 40, bottom: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 200,
                      child: boxed(
                        ctx,
                        Pick<String>(
                          value: remoteHost,
                          items: [for (final h in sshHosts) (h, h)],
                          onChanged: (v) => update(() {
                            remoteHost = v ?? remoteHost;
                            remoteTest = null;
                            changed();
                          }),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: remoteTesting
                          ? null
                          : () async {
                              update(() => remoteTesting = true);
                              try {
                                final r = await app.post('remote/test', {'host': remoteHost}) as Map;
                                update(() => remoteTest = '${r['ok'] == true ? '✓' : '✗'} ${r['message']}\n${r['details'] ?? ''}'.trim());
                              } catch (e) {
                                update(() => remoteTest = '✗ $e');
                              } finally {
                                update(() => remoteTesting = false);
                              }
                            },
                      child: Text(remoteTesting ? tr('Testing…') : tr('Test connection')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(remoteTest ?? '', style: TextStyle(fontSize: 11.5, color: Theme.of(ctx).hintColor), maxLines: 4),
                    ),
                  ],
                ),
              ),
          ],
        ],
      );
    },
    onSubmit: () async {
      final list = [
        for (final a in agents)
          {
            'agent_type': a.type,
            'name': a.name.text.trim(),
            'role': a.role.text.trim(),
            'initial_task': a.task.text.trim(),
            'approval_mode': unattendedType(a.type) ? 'bypass' : a.mode,
            if (a.isolated) 'isolated': true,
            if (a.model.text.trim().isNotEmpty) 'model': a.model.text.trim(),
            if (a.type == 'api') 'provider': a.provider,
            if (a.type == 'claude' && a.provider.isNotEmpty) 'provider': a.provider,
            if (a.type == 'custom') 'cli': a.cli,
          },
      ];
      for (final a in agents) {
        if (a.type != 'custom') continue;
        final c = app.cliById(a.cli);
        if (c == null) throw Exception(tr('{name}: pick which CLI to run (Manage CLIs…)', {'name': a.name.text.trim()}));
        if (!c.installed) {
          throw Exception(tr('{name}: {cli} is not installed. Install: {cmd}', {'name': a.name.text.trim(), 'cli': c.name, 'cmd': c.install.isEmpty ? c.command : c.install}));
        }
      }
      if (list.any((a) => a['agent_type'] == 'api' && (a['provider'] as String).isEmpty)) {
        throw Exception(tr('Add an API provider first (Manage providers…)'));
      }
      if (list.isEmpty) throw Exception(tr('Add at least one agent'));
      if (list.any((a) => (a['name'] as String).isEmpty || (a['role'] as String).isEmpty)) {
        throw Exception(tr('Every agent needs a name and a role'));
      }
      final missing = [
        for (final a in list)
          if (a['agent_type'] != 'api' && avail[a['agent_type']] == false) '${a['name']} (${a['agent_type']})',
      ];
      if (missing.isNotEmpty) throw Exception(tr('Not installed on this machine: {list}', {'list': missing.join(', ')}));
      final names = [for (final a in list) (a['name'] as String).toLowerCase()];
      final planItems = [
        for (final line in plan.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty))
          () {
            final m = RegExp(r'^([^:：]{1,60})[:：]\s*(.+)$').firstMatch(line);
            final i = m == null ? -1 : names.indexOf(m[1]!.trim().toLowerCase());
            return i >= 0 ? {'label': m![2], 'agent_name': list[i]['name']} : {'label': line};
          }(),
      ];
      if (dir.text.trim().isEmpty || name.text.trim().isEmpty) {
        throw Exception(tr('Working directory and session name are required'));
      }
      app.toast(tr('Starting team — agents take 15–60s to connect…'));
      final r = await app.post('team/create', {
        'project_dir': dir.text.trim(),
        'session_name': name.text.trim(),
        'goal': goal.text.trim(),
        'agents': list,
        'plan': planItems,
        if (skills.isNotEmpty) 'skills': skills.toList(),
        'workflow': {
          'require_reviewer_approval': wfApproval,
          'require_actionable_feedback': wfFeedback,
          'human_release': wfHuman,
          'confine': wfConfine,
        },
        if (remoteHost.isNotEmpty) 'remote': {'host': remoteHost},
      });
      app.saveDraft(draftKey, '');
      app.toast(tr('Team started: {id}', {'id': ((r as Map?)?['data'] as Map?)?['session_id'] ?? name.text.trim()}), ToastKind.ok);
    },
  );
}

/// (name, OpenAI-compatible base URL, Anthropic-compatible URL for Claude Code, default model).
/// Vendors change these: the dialog says to check them against the vendor's docs.
const _providerPresets = [
  ('DeepSeek', 'https://api.deepseek.com', 'https://api.deepseek.com/anthropic', 'deepseek-chat'),
  ('Qwen (DashScope)', 'https://dashscope.aliyuncs.com/compatible-mode/v1', 'https://dashscope.aliyuncs.com/apps/anthropic', 'qwen3-coder-plus'),
  ('Kimi (Moonshot)', 'https://api.moonshot.cn/v1', 'https://api.moonshot.cn/anthropic', 'kimi-k2-turbo-preview'),
  ('GLM (Zhipu)', 'https://open.bigmodel.cn/api/paas/v4', 'https://open.bigmodel.cn/api/anthropic', 'glm-4.6'),
  ('MiniMax', 'https://api.minimaxi.com/v1', 'https://api.minimaxi.com/anthropic', 'MiniMax-M2'),
  ('Doubao (Volcengine Ark)', 'https://ark.cn-beijing.volces.com/api/v3', '', ''),
  ('Baidu Qianfan', 'https://qianfan.baidubce.com/v2', '', ''),
  ('Tencent Hunyuan', 'https://api.hunyuan.cloud.tencent.com/v1', '', ''),
  ('StepFun', 'https://api.stepfun.com/v1', '', ''),
  ('SiliconFlow', 'https://api.siliconflow.cn/v1', '', ''),
  ('OpenAI', 'https://api.openai.com/v1', '', ''),
  ('OpenRouter', 'https://openrouter.ai/api/v1', '', ''),
  ('Ollama (local)', 'http://localhost:11434/v1', '', ''),
];

Future<void> providersDialog(BuildContext context, AppController app) async {
  await app.loadProviders();
  if (!context.mounted) return;
  var id = '';
  var keyHint = '';
  var models = <String>[];
  final name = TextEditingController(), base = TextEditingController(), key = TextEditingController();
  final model = TextEditingController(), inPrice = TextEditingController(), outPrice = TextEditingController();
  final ctxTokens = TextEditingController(), extra = TextEditingController(), anthropic = TextEditingController();
  var fetching = false;

  void fill(ApiProvider? p, {String? presetName, String? presetUrl, String? presetAnthropic, String? presetModel}) {
    final raw = p?.raw ?? const {};
    id = p?.id ?? '';
    keyHint = p?.keyHint ?? '';
    models = p?.models ?? [];
    name.text = presetName ?? p?.name ?? '';
    base.text = presetUrl ?? p?.baseUrl ?? '';
    key.clear();
    model.text = presetModel ?? p?.defaultModel ?? '';
    anthropic.text = presetAnthropic ?? p?.anthropicBaseUrl ?? '';
    // A provider saved before Claude Code could use it: offer the preset's Anthropic URL for the same vendor
    if (p != null && anthropic.text.isEmpty) {
      String norm(String u) => u.trim().replaceAll(RegExp(r'/+$'), '');
      for (final (_, u, a, _) in _providerPresets) {
        if (a.isNotEmpty && norm(u) == norm(p.baseUrl)) anthropic.text = a;
      }
    }
    inPrice.text = raw['input_price']?.toString() ?? '';
    outPrice.text = raw['output_price']?.toString() ?? '';
    ctxTokens.text = raw['context_tokens']?.toString() ?? '';
    extra.text = raw['extra_body'] is Map && (raw['extra_body'] as Map).isNotEmpty ? jsonEncode(raw['extra_body']) : '';
  }

  await formDialog(
    context,
    title: 'Model providers',
    submitLabel: 'Save provider',
    cancelLabel: 'Close',
    wide: true,
    body: (ctx, update) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr(
            'Any service with an OpenAI-compatible chat API can run an agent: DeepSeek, Qwen, Kimi, GLM, OpenRouter, a local Ollama… Keys stay on this computer (~/.multiagents/providers.json) and are never sent to the page.',
          ),
          style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor),
        ),
        const SizedBox(height: 8),
        if (app.providers.isEmpty)
          Text(
            tr('No API provider yet. Pick a preset or fill in any OpenAI-compatible endpoint.'),
            style: TextStyle(color: Theme.of(ctx).hintColor),
          ),
        for (final p in app.providers)
          Material(type: MaterialType.transparency, child: ListTile(hoverColor: AppColors.accent(context).withValues(alpha: 0.10), 
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: p.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(
                    text: '  ${p.baseUrl}',
                    style: TextStyle(fontFamily: 'Menlo', fontSize: 12, color: Theme.of(ctx).hintColor),
                  ),
                ],
              ),
            ),
            subtitle: Text(
              [
                '${tr('Key')}: ${p.keyHint.isEmpty ? tr('none') : p.keyHint}',
                if (p.defaultModel.isNotEmpty) '${tr('default model')}: ${p.defaultModel}',
                if (p.models.isNotEmpty) tr('{n} models', {'n': p.models.length}),
                if (p.anthropicBaseUrl.isNotEmpty) tr('Claude Code ready'),
              ].join(' · '),
            ),
            trailing: Wrap(
              spacing: 6,
              children: [
                OutlinedButton(onPressed: () => update(() => fill(p)), child: Text(tr('Edit'))),
                OutlinedButton(
                  style: AppButtons.outlinedColored(Theme.of(ctx).colorScheme.error),
                  onPressed: () async {
                    final ok = await confirmDialog(
                      ctx,
                      title: tr('Delete {name}?', {'name': p.name}),
                      message: tr('Agents already running on it keep running until they restart.'),
                      confirmLabel: 'Delete',
                      danger: true,
                    );
                    if (!ok) return;
                    await app.run('Delete', () => app.post('providers/delete', {'id': p.id}));
                    app.invalidateAvailability();
                    await app.loadProviders();
                    update(() {});
                  },
                  child: Text(tr('Delete')),
                ),
              ],
            ),
          )),
        sectionLabel(
          ctx,
          'Add or edit',
          trailing: [
            for (final (n, u, a, m) in _providerPresets)
              OutlinedButton(
                onPressed: () => update(() => fill(null, presetName: n, presetUrl: u, presetAnthropic: a, presetModel: m)),
                child: Text(tr(n)),
              ),
          ],
        ),
        FieldRow('Name', TextField(controller: name, decoration: dec('DeepSeek'))),
        FieldRow(
          'Base URL',
          TextField(controller: base, decoration: dec('https://api.example.com/v1')),
          hint: tr('The address before /chat/completions.'),
        ),
        FieldRow(
          'Anthropic-compatible URL',
          TextField(controller: anthropic, decoration: dec('https://api.example.com/anthropic')),
          hint: tr(
            'Optional. With it, Claude Code agents can run on this provider\'s models (Claude agent → Model source). Presets follow the vendors\' docs as of 2026-11; check them there.',
          ),
        ),
        FieldRow(
          'API key',
          TextField(
            controller: key,
            obscureText: true,
            decoration: InputDecoration(isDense: true, hintText: keyHint.isNotEmpty ? tr('saved: {hint}', {'hint': keyHint}) : 'sk-…'),
          ),
          hint: tr('Or \$NAME to read it from an environment variable. Leave empty to keep the saved key; local servers need none.'),
        ),
        FieldRow(
          'Default model',
          Row(
            children: [
              Expanded(
                child: SuggestField(controller: model, suggestions: models, hint: 'model name'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: fetching
                    ? null
                    : () async {
                        update(() => fetching = true);
                        try {
                          final r = await app.post('providers/models', {
                            'id': id,
                            'name': name.text,
                            'base_url': base.text,
                            'api_key': key.text,
                          }) as Map;
                          update(() => models = [for (final m in (r['models'] as List? ?? const [])) '$m']);
                          app.toast(tr(r['message'] as String? ?? ''), ToastKind.ok);
                        } catch (e) {
                          app.toast(tr('$e'), ToastKind.error);
                        } finally {
                          update(() => fetching = false);
                        }
                      },
                child: Text(tr('Fetch models')),
              ),
            ],
          ),
        ),
        FieldRow(
          'Price (USD / 1M tokens)',
          Row(
            children: [
              Expanded(
                child: TextField(controller: inPrice, keyboardType: TextInputType.number, decoration: dec('input')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(controller: outPrice, keyboardType: TextInputType.number, decoration: dec('output')),
              ),
            ],
          ),
        ),
        FieldRow('Context window', TextField(controller: ctxTokens, keyboardType: TextInputType.number, decoration: dec('64000'))),
        FieldRow(
          'Extra request fields',
          TextField(controller: extra, minLines: 2, maxLines: 4, decoration: dec('{"enable_search": true}')),
          hint: tr("JSON merged into every request, for provider options such as Qwen's built-in web search."),
        ),
      ],
    ),
    onSubmit: () async {
      if (name.text.trim().isEmpty || base.text.trim().isEmpty) throw Exception(tr('Name and base URL are required'));
      num? n(TextEditingController c) => c.text.trim().isEmpty ? null : num.tryParse(c.text.trim());
      final r = await app.post('providers/save', {
        'id': id,
        'name': name.text.trim(),
        'base_url': base.text.trim(),
        'api_key': key.text,
        'default_model': model.text.trim(),
        'extra_body': extra.text,
        'input_price': n(inPrice),
        'output_price': n(outPrice),
        'context_tokens': n(ctxTokens),
        'anthropic_base_url': anthropic.text.trim(),
      });
      app.invalidateAvailability();
      await app.loadProviders();
      app.toast(tr((r as Map?)?['message'] as String? ?? 'Saved'), ToastKind.ok);
    },
  );
}

Future<void> brokerDialog(BuildContext context, AppController app) async {
  Json info;
  try {
    info = ((await app.api!.get('/api/broker')) as Map).cast();
  } catch (e) {
    app.toast(tr('Broker status failed: {error}', {'error': '$e'}), ToastKind.error);
    return;
  }
  if (!context.mounted) return;
  await formDialog(
    context,
    title: 'Broker',
    submitLabel: 'Close',
    showCancel: false,
    body: (ctx, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldRow(
          'Status',
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Dot(info['alive'] == true ? Palette.green : Palette.red),
                const SizedBox(width: 6),
                Text(tr(info['alive'] == true ? 'running' : 'not running')),
              ],
            ),
          ),
        ),
        FieldRow('URL', Padding(padding: const EdgeInsets.only(top: 10), child: SelectableText('${info['url']}'))),
        FieldRow(
          'Sessions',
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(tr('{n} ({active} active)', {'n': info['sessions'], 'active': info['active_sessions']})),
          ),
        ),
        FieldRow('Peers', Padding(padding: const EdgeInsets.only(top: 10), child: Text(tr('{n} registered', {'n': info['peers']})))),
        FieldRow(
          'Current session',
          Padding(padding: const EdgeInsets.only(top: 10), child: SelectableText('${info['current_session'] ?? '—'}')),
        ),
        FieldRow(
          'This dashboard runs',
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(tr('{n} agent(s) of the current session', {'n': app.state?.managedSlots.length ?? 0})),
          ),
        ),
      ],
    ),
    onSubmit: () async {},
  );
}

const appVersion = '1.0.0';

// --- App settings: connection, local backend, language, theme ---

Future<void> appSettingsDialog(BuildContext context, AppController app) async {
  var mode = app.mode;
  var lan = app.lan;
  final url = TextEditingController(text: app.remoteUrl);
  final token = TextEditingController(text: app.token);
  final port = TextEditingController(text: '${app.port}');
  final dir = TextEditingController(text: app.backendDir);
  final canLocal = app.backend.supported;
  // The network proxy is a setting of the backend the agents run on (null: not connected, or an older backend)
  final proxy = await loadProxySetting(app);
  var proxyOn = proxy?.enabled ?? false;
  final proxyPort = TextEditingController(text: '${proxy?.port ?? ''}');
  if (!context.mounted) return;
  await formDialog(
    context,
    title: 'Settings',
    submitLabel: 'Connect',
    wide: true,
    body: (ctx, update) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        sectionLabel(ctx, 'Connection'),
        if (canLocal)
          SegmentedButton<ConnMode>(
            segments: [
              ButtonSegment(value: ConnMode.local, label: Text(tr('Local backend')), icon: const Icon(Icons.computer_outlined, size: 16)),
              ButtonSegment(value: ConnMode.remote, label: Text(tr('Remote server')), icon: const Icon(Icons.cloud_outlined, size: 16)),
            ],
            selected: {mode},
            onSelectionChanged: (s) => update(() => mode = s.first),
          ),
        const SizedBox(height: 12),
        if (mode == ConnMode.remote)
          FieldRow('Server URL', TextField(controller: url, decoration: dec('http://192.168.1.10:7900')))
        else ...[
          FieldRow('Port', TextField(controller: port, keyboardType: TextInputType.number, decoration: dec('7900'))),
          FieldRow(
            'Backend folder',
            Row(
              children: [
                Expanded(
                  child: TextField(controller: dir, decoration: dec(app.backend.resolvedDir ?? 'auto')),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () async {
                    final d = await getDirectoryPath();
                    if (d != null) update(() => dir.text = d);
                  },
                  child: Text(tr('Choose…')),
                ),
              ],
            ),
            hint: 'auto: Contents/Resources/backend → ../backend',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: lan,
            onChanged: (v) => update(() => lan = v),
            title: Text(tr('Allow LAN access (phones, tablets)'), style: const TextStyle(fontSize: 13.5)),
            subtitle: Text(
              tr("Requires an access token. Other devices connect to http://<this Mac's IP>:<port> with it."),
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
        FieldRow('Access token', TextField(controller: token, obscureText: true, decoration: dec('optional'))),
        if (proxy != null) ...[
          sectionLabel(ctx, 'Network proxy'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: proxyOn,
            onChanged: (v) => update(() => proxyOn = v),
            title: Text(tr('Use a local proxy for agents'), style: const TextStyle(fontSize: 13.5)),
            subtitle: Text(
              tr('Claude, Codex and Gemini (and the quota checks) go through 127.0.0.1:<port>. Applies to agents started from now on.'),
              style: const TextStyle(fontSize: 12),
            ),
          ),
          if (proxyOn)
            FieldRow(
              'Proxy port',
              TextField(key: const ValueKey('proxy-port'), controller: proxyPort, keyboardType: TextInputType.number, decoration: dec('7890')),
              hint: tr('The HTTP / mixed port of your proxy app (Clash, V2Ray…)'),
            ),
        ],
        sectionLabel(ctx, 'Language'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'zh', label: Text('中文')),
            ButtonSegment(value: 'en', label: Text('English')),
          ],
          selected: {I18n.lang},
          onSelectionChanged: (s) => update(() => app.setLang(s.first)),
        ),
        sectionLabel(ctx, 'Notifications'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: app.notificationsOn,
          onChanged: (v) => update(() => app.setNotifications(v)),
          title: Text(tr('Notify me when an agent needs me'), style: const TextStyle(fontSize: 13.5)),
          subtitle: Text(
            tr('While the window is in the background or closed: approvals, messages to you, the final sign-off.'),
            style: const TextStyle(fontSize: 12),
          ),
        ),
        sectionLabel(ctx, 'About'),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: Image.asset('assets/logo.png', width: 18, height: 18),
            label: Text(tr('About Synetheon')),
            onPressed: () => showAboutDialog(
              context: ctx,
              applicationName: 'Synetheon · 智谕',
              applicationVersion: appVersion,
              applicationIcon: Image.asset('assets/logo.png', width: 56, height: 56),
              applicationLegalese: '© 2026 Shanghai Punovia Technology Co., Ltd. · MIT License\nBased on multiagents © 2026 Arman Andreasyan (MIT)',
              children: [
                const SizedBox(height: 12),
                Text(tr('Based on multiagents by Arman Andreasyan (MIT), github.com/zetbrush/multiagents.')),
                const SizedBox(height: 8),
                Text(
                  tr('Works with Claude Code, Codex and Gemini/Antigravity; not affiliated with Anthropic, OpenAI or Google.'),
                  style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor),
                ),
              ],
            ),
          ),
        ),
        sectionLabel(ctx, 'Theme'),
        SegmentedButton<ThemeMode>(
          segments: [
            ButtonSegment(value: ThemeMode.system, label: Text(tr('Follow system'))),
            ButtonSegment(value: ThemeMode.light, label: Text(tr('Light'))),
            ButtonSegment(value: ThemeMode.dark, label: Text(tr('Dark'))),
          ],
          selected: {app.themeMode},
          onSelectionChanged: (s) => update(() => app.setTheme(s.first)),
        ),
        sectionLabel(ctx, 'Tutorial'),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.school_outlined, size: 16),
            label: Text(tr('Replay the tutorial')),
            onPressed: () async {
              await resetTours(app);
              if (!ctx.mounted) return;
              Navigator.of(ctx).pop();
              app.tourRequested = true;
              app.refresh();
            },
          ),
        ),
        sectionLabel(ctx, 'Typeface'),
        Pick<String>(
          value: AppFonts.current.id,
          items: [for (final f in AppFonts.choices) (f.id, tr(f.label))],
          onChanged: (v) => update(() => app.setFont(v ?? 'songti')),
        ),
        const SizedBox(height: 10),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          value: app.planMeterOn,
          onChanged: (v) => update(() => app.setPlanMeter(v ?? true)),
          title: Text(tr('Show plan usage in the top bar')),
          subtitle: Text(tr('One gauge per logged-in agent CLI; click it for the details.'), style: TextStyle(fontSize: 12, color: Theme.of(ctx).hintColor)),
        ),
      ],
    ),
    onSubmit: () async {
      final p = int.tryParse(port.text.trim());
      if (mode == ConnMode.local && (p == null || p < 1 || p > 65535)) throw Exception('Port 1–65535');
      if (mode == ConnMode.local && lan && token.text.trim().length < 12) {
        throw Exception('LAN access needs an access token of at least 12 characters');
      }
      if (mode == ConnMode.remote && Uri.tryParse(url.text.trim())?.hasScheme != true) throw Exception('http://host:port');
      if (proxy != null) {
        final pp = int.tryParse(proxyPort.text.trim());
        if (proxyOn && (pp == null || pp < 1 || pp > 65535)) throw Exception(tr('Proxy port must be a whole number from 1 to 65535'));
        final port = pp ?? proxy.port;
        if (proxyOn != proxy.enabled || port != proxy.port) await saveProxySetting(app, ProxySetting(proxyOn, port));
      }
      await app.saveSettings(
        mode: mode,
        remoteUrl: url.text.trim(),
        token: token.text.trim(),
        port: p ?? app.port,
        lan: lan,
        backendDir: dir.text.trim(),
      );
    },
  );
}

Future<void> backendLogDialog(BuildContext context, AppController app) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: Text(tr('Backend log')),
    content: SizedBox(
      width: 820,
      height: 480,
      child: ListenableBuilder(listenable: app, builder: (_, _) => Mono(app.backend.log.isEmpty ? '—' : app.backend.log.join('\n'))),
    ),
    actions: [
      if (app.backend.status == BackendStatus.running || app.backend.status == BackendStatus.external)
        TextButton(onPressed: () => app.backend.stop(), child: Text(tr('Stop local backend'))),
      TextButton(onPressed: () => app.connect(), child: Text(tr('Restart local backend'))),
      FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Close'))),
    ],
  ),
);

/// The backend's network proxy setting (backend shared/settings.ts).
class ProxySetting {
  const ProxySetting(this.enabled, this.port);
  final bool enabled;
  final int port;
}

/// Reads the proxy setting; null when not connected or the backend predates it.
Future<ProxySetting?> loadProxySetting(AppController app) async {
  if (app.api == null) return null;
  try {
    final r = await app.post('proxy/get', {});
    if (r is! Map) return null;
    return ProxySetting(r['enabled'] == true, (r['port'] as num?)?.toInt() ?? 7890);
  } catch (_) {
    return null;
  }
}

/// Saves it and says what happened: on (and whether a proxy answers on that port) or off.
Future<void> saveProxySetting(AppController app, ProxySetting p) async {
  final r = await app.post('proxy/save', {'enabled': p.enabled, 'port': p.port});
  if (!p.enabled) {
    app.toast(tr('Proxy off: agents started from now on connect directly'), ToastKind.ok);
  } else if (r is Map && r['listening'] == false) {
    app.toast(tr('Proxy saved, but nothing is listening on 127.0.0.1:{port} — start your proxy app or check the port', {'port': p.port}), ToastKind.warn);
  } else {
    app.toast(tr('Proxy on: agents started from now on use 127.0.0.1:{port}', {'port': p.port}), ToastKind.ok);
  }
}
