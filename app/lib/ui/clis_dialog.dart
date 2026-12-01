// Settings → Agent CLIs: any agent CLI as a team member (agent type "custom", backend
// shared/cli-profiles.ts). Presets for Qwen Code, Kimi, iFlow, CodeBuddy, Copilot, Cursor,
// opencode and Gemini CLI can be edited; any other CLI can be added. "Check" finds the
// executable and its version, "Try it" runs one short real turn to check the arguments.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'dialogs.dart';
import 'widgets.dart';

const _mcpModes = [
  ('file', 'MCP config file in the arguments ({mcp_file})'),
  ('settings', 'Settings file in the project (mcpServers)'),
  ('opencode', 'opencode.json in the project'),
  ('none', 'No MCP support (no team tools)'),
];

Future<void> clisDialog(BuildContext context, AppController app) async {
  await app.loadClis();
  if (!context.mounted) return;
  var id = '';
  var builtin = false;
  var mcp = 'file';
  var output = 'text';
  final name = TextEditingController(), vendor = TextEditingController(), command = TextEditingController();
  final args = TextEditingController(), modelArgs = TextEditingController(), mcpPath = TextEditingController();
  final env = TextEditingController(), models = TextEditingController(), stateDirs = TextEditingController();
  final results = <String, String>{};
  final busy = <String>{};

  void fill(CliProfile? p) {
    id = p?.id ?? '';
    builtin = p?.builtin ?? false;
    name.text = p?.name ?? '';
    vendor.text = p?.vendor ?? '';
    command.text = p?.command ?? '';
    args.text = (p?.args ?? const ['-p', '{prompt}']).join('\n');
    modelArgs.text = (p?.modelArgs ?? const ['--model', '{model}']).join('\n');
    mcp = p?.mcpKind ?? 'file';
    mcpPath.text = p?.mcpPath ?? '';
    output = p?.output ?? 'text';
    env.text = [for (final e in (p?.env ?? const <String, String>{}).entries) '${e.key}=${e.value}'].join('\n');
    models.text = (p?.models ?? const []).join('\n');
    stateDirs.text = (p?.stateDirs ?? const []).join('\n');
  }

  fill(null);

  Future<void> test(StateSetter update, CliProfile p, {required bool run}) async {
    update(() => busy.add(p.id));
    try {
      final r = await app.post('clis/test', {'id': p.id, 'run': run}) as Map;
      final lines = <String>[
        '${r['message'] ?? ''}',
        if (r['path'] != null) '${tr('Path')}: ${r['path']}',
        if (r['command'] != null) '\$ ${r['command']}',
        if ((r['output'] as String? ?? '').trim().isNotEmpty) '${tr('Output')}: ${(r['output'] as String).trim()}',
        if ((r['stderr'] as String? ?? '').trim().isNotEmpty) 'stderr: ${(r['stderr'] as String).trim()}',
      ];
      update(() => results[p.id] = lines.join('\n'));
      if (run) app.toast(tr(r['message'] as String? ?? ''), r['ok'] == true ? ToastKind.ok : ToastKind.warn);
    } catch (e) {
      update(() => results[p.id] = '$e');
    } finally {
      update(() => busy.remove(p.id));
    }
  }

  await formDialog(
    context,
    title: 'Agent CLIs',
    submitLabel: 'Save CLI',
    cancelLabel: 'Close',
    wide: true,
    body: (ctx, update) {
      final hint = Theme.of(ctx).hintColor;
      final mono = TextStyle(fontFamily: 'Menlo', fontSize: 11.5, color: hint);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(
              'Any agent CLI that runs a prompt non-interactively can join a team as "Other agent CLI". With MCP support it also gets the team tools (messages, plan, reviews). Each turn is one run of the CLI; a message starts it again.',
            ),
            style: TextStyle(fontSize: 12, color: hint),
          ),
          const SizedBox(height: 8),
          for (final p in app.clis)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        p.installed ? Icons.check_circle_outline_rounded : Icons.radio_button_unchecked,
                        size: 16,
                        color: p.installed ? Colors.green : hint,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(text: p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                              if (p.vendor.isNotEmpty) TextSpan(text: '  ${p.vendor}', style: TextStyle(fontSize: 12, color: hint)),
                              TextSpan(text: '  ${p.command}', style: mono),
                              TextSpan(
                                text: p.installed ? '' : '  ${tr('not installed')}',
                                style: TextStyle(fontSize: 12, color: hint),
                              ),
                              if (!p.verified && p.builtin)
                                TextSpan(text: '  ${tr('preset not yet tried here')}', style: TextStyle(fontSize: 11.5, color: hint)),
                            ],
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          if (!p.installed && p.install.isNotEmpty)
                            OutlinedButton(
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: p.install));
                                app.toast(tr('Copied: {cmd}', {'cmd': p.install}), ToastKind.ok);
                              },
                              child: Text(tr('Copy install command')),
                            ),
                          if (p.installed)
                            OutlinedButton(
                              onPressed: busy.contains(p.id) ? null : () => test(update, p, run: true),
                              child: Text(busy.contains(p.id) ? tr('Running…') : tr('Try it')),
                            ),
                          OutlinedButton(onPressed: () => update(() => fill(p)), child: Text(tr('Edit'))),
                          if (!p.builtin)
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
                                await app.run('Delete', () => app.post('clis/delete', {'id': p.id}));
                                app.invalidateAvailability();
                                await app.loadClis();
                                update(() {});
                              },
                              child: Text(tr('Delete')),
                            ),
                        ],
                      ),
                    ],
                  ),
                  if (results[p.id] != null)
                    Container(
                      margin: const EdgeInsets.only(left: 24, top: 4),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border.all(color: Theme.of(ctx).dividerColor),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: SelectableText(results[p.id]!, style: mono),
                    ),
                ],
              ),
            ),
          sectionLabel(
            ctx,
            id.isEmpty ? 'Add a CLI' : (builtin ? 'Edit preset' : 'Edit'),
            trailing: [
              if (id.isNotEmpty) OutlinedButton(onPressed: () => update(() => fill(null)), child: Text(tr('New CLI'))),
              if (id.isNotEmpty && builtin)
                OutlinedButton(
                  onPressed: () async {
                    try {
                      await app.post('clis/delete', {'id': id});
                      app.toast(tr('Preset restored'), ToastKind.ok);
                    } catch (_) {
                      app.toast(tr('This preset has not been edited'), ToastKind.info);
                    }
                    await app.loadClis();
                    update(() => fill(app.cliById(id)));
                  },
                  child: Text(tr('Restore preset')),
                ),
            ],
          ),
          FieldRow('Name', TextField(controller: name, decoration: dec('My agent CLI'))),
          FieldRow('Vendor', TextField(controller: vendor, decoration: dec('optional'))),
          FieldRow(
            'Command',
            TextField(controller: command, decoration: dec('mycli')),
            hint: tr('The executable, found on your PATH (or an absolute path).'),
          ),
          FieldRow(
            'Arguments',
            TextField(controller: args, minLines: 3, maxLines: 8, style: const TextStyle(fontFamily: 'Menlo', fontSize: 12.5), decoration: dec('-p\n{prompt}')),
            hint: tr(
              'One argument per line. {prompt} is the task, {mcp_file} the MCP config file, {cwd} the project folder. Include the CLI\'s non-interactive and auto-approve flags.',
            ),
          ),
          FieldRow(
            'Model arguments',
            TextField(controller: modelArgs, minLines: 2, maxLines: 3, style: const TextStyle(fontFamily: 'Menlo', fontSize: 12.5), decoration: dec('--model\n{model}')),
            hint: tr('Added only when the agent has a model set.'),
          ),
          FieldRow(
            'Team tools (MCP)',
            boxed(
              ctx,
              Pick<String>(
                value: mcp,
                items: [for (final m in _mcpModes) (m.$1, tr(m.$2))],
                onChanged: (v) => update(() => mcp = v ?? 'file'),
              ),
            ),
          ),
          if (mcp == 'settings')
            FieldRow(
              'Settings file',
              TextField(controller: mcpPath, decoration: dec('.mycli/settings.json')),
              hint: tr('Inside the project; the team-tools server is merged under "mcpServers".'),
            ),
          FieldRow(
            'Output',
            boxed(
              ctx,
              Pick<String>(
                value: output,
                items: [('text', tr('Plain text')), ('stream', tr('JSON lines (stream-json)'))],
                onChanged: (v) => update(() => output = v ?? 'text'),
              ),
            ),
          ),
          FieldRow(
            'State folders',
            TextField(controller: stateDirs, minLines: 1, maxLines: 3, decoration: dec('.mycli')),
            hint: tr('Folders in your home folder the CLI writes its own state to (login, sessions). The project sandbox lets it write there; one per line.'),
          ),
          FieldRow(
            'Environment',
            TextField(controller: env, minLines: 1, maxLines: 4, style: const TextStyle(fontFamily: 'Menlo', fontSize: 12.5), decoration: dec('NAME=value')),
          ),
          FieldRow('Models', TextField(controller: models, minLines: 1, maxLines: 4, decoration: dec('suggested model names, one per line'))),
        ],
      );
    },
    onSubmit: () async {
      List<String> lines(TextEditingController c) => c.text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
      final r = await app.post('clis/save', {
        if (id.isNotEmpty) 'id': id,
        'name': name.text.trim(),
        'vendor': vendor.text.trim(),
        'command': command.text.trim(),
        'args': lines(args),
        'model_args': lines(modelArgs),
        'mcp': {'kind': mcp, if (mcp == 'settings') 'path': mcpPath.text.trim()},
        'output': output,
        'env': env.text,
        'models': lines(models),
        'state_dirs': lines(stateDirs),
      });
      app.invalidateAvailability();
      await app.loadClis();
      app.toast(tr((r as Map?)?['message'] as String? ?? 'Saved'), ToastKind.ok);
    },
  );
}
