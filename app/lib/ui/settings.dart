// Settings: one window, a section list on the left and its page on the right. Appearance applies
// at once; the connection has its own "Save and reconnect".
import 'update_dialog.dart';
import '../core/version.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import 'clis_dialog.dart';
import 'dialogs.dart';
import 'remote_access.dart';
import 'setup.dart';
import 'tour.dart';
import 'widgets.dart';

class SettingsSection {
  const SettingsSection(this.id, this.icon, this.label, this.blurb);
  final String id;
  final IconData icon;
  final String label, blurb;
}

const settingsSections = [
  SettingsSection('appearance', Icons.palette_outlined, 'Appearance', 'Theme, typeface and language'),
  SettingsSection('agents', Icons.hub_outlined, 'Agents and models', 'Agent CLIs, logins, model APIs'),
  SettingsSection('display', Icons.notifications_none_rounded, 'Notifications and display', 'Alerts and the top bar'),
  SettingsSection('connection', Icons.lan_outlined, 'Connection', 'Local backend, server, proxy'),
  SettingsSection('remote', Icons.public_rounded, 'Watch from anywhere', 'Other devices and the web'),
  SettingsSection('help', Icons.school_outlined, 'Tutorial and help', 'Guided tours, setup, logs'),
  SettingsSection('about', Icons.info_outline_rounded, 'About', 'Version, company, licenses'),
];

Future<void> settingsWindow(BuildContext context, AppController app, {String section = 'appearance'}) => showDialog<void>(
  context: context,
  builder: (ctx) {
    final size = MediaQuery.sizeOf(ctx);
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: (size.width - 48).clamp(560.0, 1040.0),
        height: (size.height - 48).clamp(480.0, 720.0),
        child: _Settings(app: app, initial: section),
      ),
    );
  },
);

class _Settings extends StatefulWidget {
  const _Settings({required this.app, required this.initial});
  final AppController app;
  final String initial;
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  late String _id = widget.initial;
  AppController get app => widget.app;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    final narrow = MediaQuery.sizeOf(context).width < 760;
    final sec = settingsSections.firstWhere((s) => s.id == _id);
    final nav = Container(
      width: narrow ? 64 : 230,
      color: theme.colorScheme.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(narrow ? 14 : 20, 22, 12, 18),
            child: narrow
                ? Icon(Icons.settings_outlined, color: gold)
                : Row(
                    children: [
                      Ornament(color: gold),
                      const SizedBox(width: 10),
                      Text(tr('Settings'), style: AppFonts.title.copyWith(fontSize: 20, letterSpacing: 3, color: theme.colorScheme.onSurface)),
                    ],
                  ),
          ),
          for (final s in settingsSections)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              child: HoverInk(
                onTap: () => setState(() => _id = s.id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: EdgeInsets.symmetric(horizontal: narrow ? 12 : 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: _id == s.id ? gold.withValues(alpha: 0.14) : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    border: Border(left: BorderSide(color: _id == s.id ? gold : Colors.transparent, width: 2)),
                  ),
                  child: Row(
                    children: [
                      Icon(s.icon, size: 18, color: _id == s.id ? gold : theme.hintColor),
                      if (!narrow) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr(s.label), style: TextStyle(fontSize: 13.5, fontWeight: _id == s.id ? FontWeight.w600 : FontWeight.w500)),
                              Text(tr(s.blurb), style: TextStyle(fontSize: 11, color: theme.hintColor), overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(28, 18, 12, 14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: gold.withValues(alpha: 0.35), width: 0.8))),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr(sec.label), style: AppFonts.title.copyWith(fontSize: 19, color: theme.colorScheme.onSurface, letterSpacing: 1.5)),
                    const SizedBox(height: 2),
                    Text(tr(sec.blurb), style: TextStyle(fontSize: 12, color: theme.hintColor)),
                  ],
                ),
              ),
              IconButton(tooltip: tr('Close'), icon: const Icon(Icons.close_rounded, size: 18), onPressed: () => Navigator.of(context).pop()),
            ],
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: SingleChildScrollView(
              key: ValueKey(_id),
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 28),
              child: switch (_id) {
                'appearance' => _Appearance(app: app, rebuild: () => setState(() {})),
                'agents' => _Agents(app: app),
                'display' => _Display(app: app, rebuild: () => setState(() {})),
                'connection' => _Connection(app: app),
                'remote' => RemoteAccessPanel(app: app),
                'help' => _Help(app: app),
                _ => _About(app: app),
              },
            ),
          ),
        ),
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        nav,
        VerticalDivider(width: 1, color: theme.dividerColor),
        Expanded(child: page),
      ],
    );
  }
}

// --- Building blocks ---

/// A titled group: serif heading, a short line on what it does, then the controls.
class SettingGroup extends StatelessWidget {
  const SettingGroup({super.key, required this.title, this.note, required this.child});
  final String title;
  final String? note;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr(title), style: AppFonts.title.copyWith(fontSize: 15, color: theme.colorScheme.onSurface, letterSpacing: 1)),
          if (note != null) ...[
            const SizedBox(height: 3),
            Text(tr(note!), style: TextStyle(fontSize: 12, color: theme.hintColor, height: 1.5)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// A choice card: hover wash, gold edge when chosen.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({super.key, required this.selected, required this.onTap, required this.child, this.width});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final double? width;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    return SizedBox(
      width: width,
      child: HoverInk(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? gold.withValues(alpha: 0.08) : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: selected ? gold : theme.dividerColor, width: selected ? 1.4 : 0.8),
          ),
          child: Stack(
            children: [
              child,
              if (selected)
                Positioned(
                  right: 0,
                  top: 0,
                  child: Transform.rotate(angle: 0.7854, child: Container(width: 6, height: 6, color: gold)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Appearance extends StatelessWidget {
  const _Appearance({required this.app, required this.rebuild});
  final AppController app;
  final VoidCallback rebuild;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget swatch(Color page, Color card, Color ink, Color accent) => Container(
      height: 58,
      decoration: BoxDecoration(color: page, borderRadius: BorderRadius.circular(6), border: Border.all(color: theme.dividerColor, width: 0.6)),
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          Container(width: 18, color: card),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(height: 5, width: 54, color: ink),
                const SizedBox(height: 6),
                Container(height: 4, width: 76, color: ink.withValues(alpha: 0.35)),
                const SizedBox(height: 6),
                Container(height: 9, width: 30, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2))),
              ],
            ),
          ),
        ],
      ),
    );
    Widget themeCard(ThemeMode m, String label, Widget preview) => ChoiceCard(
      width: 170,
      selected: app.themeMode == m,
      onTap: () {
        app.setTheme(m);
        rebuild();
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [preview, const SizedBox(height: 8), Text(tr(label), style: const TextStyle(fontSize: 13))]),
    );
    final light = swatch(AppColors.paper, AppColors.ivory, AppColors.ink, AppColors.primaryLight);
    final dark = swatch(const Color(0xFF111319), const Color(0xFF181B23), const Color(0xFFECE5D6), AppColors.goldLight);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingGroup(
          title: 'Theme',
          note: 'Rice paper and ink by day, ink and gold at night — or follow the system.',
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              themeCard(ThemeMode.system, 'Follow system', Row(children: [Expanded(child: light), const SizedBox(width: 4), Expanded(child: dark)])),
              themeCard(ThemeMode.light, 'Light', light),
              themeCard(ThemeMode.dark, 'Dark', dark),
            ],
          ),
        ),
        SettingGroup(
          title: 'Chinese font',
          note: 'Used for Chinese text everywhere. Only fonts installed on this computer are listed.',
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final f in AppFonts.offered)
                ChoiceCard(
                  width: 150,
                  selected: AppFonts.current.id == f.id,
                  onTap: () {
                    app.setFont(f.id);
                    rebuild();
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('智谕之道', style: TextStyle(fontFamily: f.family, fontFamilyFallback: f.fallback, fontSize: 22, height: 1.3)),
                      const SizedBox(height: 4),
                      Text(tr(f.label), style: TextStyle(fontFamily: f.family, fontFamilyFallback: f.fallback, fontSize: 12, color: theme.hintColor)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SettingGroup(
          title: 'English font',
          note: 'For English words and digits; Chinese characters keep the Chinese font. Code and the terminal keep a monospace font.',
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final f in AppFonts.latinOffered)
                ChoiceCard(
                  width: 150,
                  selected: AppFonts.latin.id == f.id,
                  onTap: () {
                    app.setLatinFont(f.id);
                    rebuild();
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Synetheon 2026',
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: TextStyle(
                          fontFamily: f.id == 'same' ? AppFonts.current.family : f.family,
                          fontFamilyFallback: f.id == 'same' ? AppFonts.current.fallback : null,
                          fontSize: 19,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(tr(f.label), style: TextStyle(fontSize: 12, color: theme.hintColor)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SettingGroup(
          title: 'Language',
          child: Wrap(
            spacing: 10,
            children: [
              for (final (id, label) in const [('zh', '中文'), ('en', 'English')])
                ChoiceCard(
                  width: 150,
                  selected: I18n.lang == id,
                  onTap: () {
                    app.setLang(id);
                    rebuild();
                  },
                  child: Text(label, style: const TextStyle(fontSize: 15)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Display extends StatelessWidget {
  const _Display({required this.app, required this.rebuild});
  final AppController app;
  final VoidCallback rebuild;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SettingGroup(
        title: 'Notifications',
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: app.notificationsOn,
          onChanged: (v) {
            app.setNotifications(v);
            rebuild();
          },
          title: Text(tr('Notify me when an agent needs me')),
          subtitle: Text(tr('While the window is in the background or closed: approvals, messages to you, the final sign-off.')),
        ),
      ),
      SettingGroup(
        title: 'Push to iPhone and Mac',
        note: 'Through Apple Push Notification service: approvals and messages to you reach your devices even when the app is closed.',
        child: _PushSettings(app: app),
      ),
      SettingGroup(
        title: 'Top bar',
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: app.planMeterOn,
          onChanged: (v) {
            app.setPlanMeter(v);
            rebuild();
          },
          title: Text(tr('Show plan usage in the top bar')),
          subtitle: Text(tr('One gauge per logged-in agent CLI; click it for the details.')),
        ),
      ),
    ],
  );
}

class _Agents extends StatelessWidget {
  const _Agents({required this.app});
  final AppController app;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SettingGroup(
        title: 'Agent CLIs',
        note: 'Which command-line agents are installed and logged in on this computer, with a live test of each.',
        child: SetupStatusList(app: app, compact: true),
      ),
      SettingGroup(
        title: 'Set up step by step',
        note: 'Install, log in and test each CLI with commands to copy and paste.',
        child: Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
            label: Text(tr('Open the setup guide')),
            onPressed: () => showSetupWizard(context, app, force: true),
          ),
        ),
      ),
      SettingGroup(
        title: 'More agents and models',
        note: 'Other agent CLIs (Qwen Code, Kimi, Copilot…) and model APIs (DeepSeek, Qwen, Kimi, GLM, OpenAI-compatible…).',
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(icon: const Icon(Icons.terminal_outlined, size: 16), label: Text(tr('Agent CLIs…')), onPressed: () => clisDialog(context, app)),
            OutlinedButton.icon(icon: const Icon(Icons.key_outlined, size: 16), label: Text(tr('Model providers…')), onPressed: () => providersDialog(context, app)),
          ],
        ),
      ),
    ],
  );
}

class _Connection extends StatefulWidget {
  const _Connection({required this.app});
  final AppController app;
  @override
  State<_Connection> createState() => _ConnectionState();
}

class _ConnectionState extends State<_Connection> {
  AppController get app => widget.app;
  late var mode = app.mode;
  late var lan = app.lan;
  late final url = TextEditingController(text: app.remoteUrl);
  late final token = TextEditingController(text: app.token);
  late final port = TextEditingController(text: '${app.port}');
  late final dir = TextEditingController(text: app.backendDir);
  ProxySetting? proxy;
  bool proxyOn = false;
  final proxyPort = TextEditingController();
  String? error;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    loadProxySetting(app).then((p) {
      if (!mounted || p == null) return;
      setState(() {
        proxy = p;
        proxyOn = p.enabled;
        proxyPort.text = '${p.port}';
      });
    });
  }

  Future<void> _save() async {
    setState(() {
      error = null;
      saving = true;
    });
    try {
      final p = int.tryParse(port.text.trim());
      if (mode == ConnMode.local && (p == null || p < 1 || p > 65535)) throw Exception(tr('Port 1–65535'));
      if (mode == ConnMode.local && lan && token.text.trim().length < 12) throw Exception(tr('LAN access needs an access token of at least 12 characters'));
      if (mode == ConnMode.remote && Uri.tryParse(url.text.trim())?.hasScheme != true) throw Exception('http://host:port');
      if (proxy != null) {
        final pp = int.tryParse(proxyPort.text.trim());
        if (proxyOn && (pp == null || pp < 1 || pp > 65535)) throw Exception(tr('Proxy port must be a whole number from 1 to 65535'));
        final n = pp ?? proxy!.port;
        if (proxyOn != proxy!.enabled || n != proxy!.port) await saveProxySetting(app, ProxySetting(proxyOn, n));
      }
      await app.saveSettings(mode: mode, remoteUrl: url.text.trim(), token: token.text.trim(), port: p ?? app.port, lan: lan, backendDir: dir.text.trim());
      app.toast(tr('Saved — reconnected'), ToastKind.ok);
    } catch (e) {
      setState(() => error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingGroup(
          title: 'Where the backend runs',
          note: 'Usually on this computer. A remote server is a Synetheon backend already running elsewhere.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (app.backend.supported)
                SegmentedButton<ConnMode>(
                  segments: [
                    ButtonSegment(value: ConnMode.local, label: Text(tr('Local backend')), icon: const Icon(Icons.computer_outlined, size: 16)),
                    ButtonSegment(value: ConnMode.remote, label: Text(tr('Remote server')), icon: const Icon(Icons.cloud_outlined, size: 16)),
                  ],
                  selected: {mode},
                  onSelectionChanged: (s) => setState(() => mode = s.first),
                ),
              const SizedBox(height: 14),
              if (mode == ConnMode.remote)
                FieldRow('Server URL', TextField(controller: url, decoration: dec('http://192.168.1.10:7900')))
              else ...[
                FieldRow('Port', TextField(controller: port, keyboardType: TextInputType.number, decoration: dec('7900'))),
                FieldRow(
                  'Backend folder',
                  Row(
                    children: [
                      Expanded(child: TextField(controller: dir, decoration: dec(app.backend.resolvedDir ?? 'auto'))),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () async {
                          final d = await getDirectoryPath();
                          if (d != null) setState(() => dir.text = d);
                        },
                        child: Text(tr('Choose…')),
                      ),
                    ],
                  ),
                  hint: defaultTargetPlatform == TargetPlatform.macOS ? 'auto: Contents/Resources/backend → ../backend' : r'auto: the backend folder next to the program',
                ),
              ],
              FieldRow('Access token', TextField(controller: token, obscureText: true, decoration: dec('optional'))),
            ],
          ),
        ),
        if (mode == ConnMode.local)
          SettingGroup(
            title: 'Local network',
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: lan,
              onChanged: (v) => setState(() => lan = v),
              title: Text(tr('Allow LAN access (phones, tablets)')),
              subtitle: Text(tr("Requires an access token. Other devices connect to http://<this computer's IP>:<port> with it.")),
            ),
          ),
        if (proxy != null)
          SettingGroup(
            title: 'Network proxy',
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: proxyOn,
                  onChanged: (v) => setState(() => proxyOn = v),
                  title: Text(tr('Use a local proxy for agents')),
                  subtitle: Text(tr('Claude, Codex and Gemini (and the quota checks) go through 127.0.0.1:<port>. Applies to agents started from now on.')),
                ),
                if (proxyOn)
                  FieldRow('Proxy port', TextField(key: const ValueKey('proxy-port'), controller: proxyPort, keyboardType: TextInputType.number, decoration: dec('7890')), hint: tr('The HTTP / mixed port of your proxy app (Clash, V2Ray…)')),
              ],
            ),
          ),
        if (error != null)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(error!, style: TextStyle(color: theme.colorScheme.error))),
        Row(
          children: [
            FilledButton.icon(
              icon: saving ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync_rounded, size: 18),
              label: Text(tr('Save and reconnect')),
              onPressed: saving ? null : _save,
            ),
            const SizedBox(width: 10),
            if (app.backend.supported) OutlinedButton(onPressed: () => backendLogDialog(context, app), child: Text(tr('Backend log'))),
          ],
        ),
      ],
    );
  }
}

class _Help extends StatelessWidget {
  const _Help({required this.app});
  final AppController app;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SettingGroup(
        title: 'Guided tours',
        note: 'Each screen and tab explains its controls the first time you open it. Play them all again from the start:',
        child: Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            icon: const Icon(Icons.replay_rounded, size: 18),
            label: Text(tr('Replay the tutorial')),
            onPressed: () async {
              await resetTours(app);
              if (!context.mounted) return;
              Navigator.of(context).pop();
              app.tourRequested = true;
              app.refresh();
            },
          ),
        ),
      ),
      SettingGroup(
        title: 'First-run setup',
        note: 'The guide that installs, logs in and tests the agent CLIs.',
        child: Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.auto_fix_high_outlined, size: 16),
            label: Text(tr('Open the setup guide')),
            onPressed: () => showSetupWizard(context, app, force: true),
          ),
        ),
      ),
    ],
  );
}

class _About extends StatelessWidget {
  const _About({required this.app});
  final AppController app;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 10),
        Image.asset('assets/logo.png', width: 84, height: 84, filterQuality: FilterQuality.medium),
        const SizedBox(height: 14),
        Text(tr('Synetheon'), style: AppFonts.title.copyWith(fontSize: 26, letterSpacing: 5, color: theme.colorScheme.onSurface)),
        Text('SYNETHEON  ·  $appVersion', style: TextStyle(fontSize: 11, letterSpacing: 3, color: gold)),
        const SizedBox(height: 14),
        Ornament(color: gold, rules: 36),
        const SizedBox(height: 14),
        Text('© 2026 上海谱纳创思科技有限公司', style: TextStyle(fontSize: 14, color: theme.colorScheme.onSurface, letterSpacing: 1)),
        Text('Shanghai Punovia Technology Co., Ltd.', style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurface)),
        const SizedBox(height: 4),
        Text(tr('Based on multiagents by Arman Andreasyan (MIT), github.com/zetbrush/multiagents.'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: theme.hintColor)),
        const SizedBox(height: 4),
        Text(
          tr('Works with Claude Code, Codex and Gemini/Antigravity; not affiliated with Anthropic, OpenAI or Google.'),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: theme.hintColor),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          icon: const Icon(Icons.system_update_alt, size: 16),
          label: Text(I18n.lang == 'zh' ? '检查新版本' : 'Check for updates'),
          onPressed: () => checkForUpdatesManually(context, app),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.description_outlined, size: 16),
          label: Text(tr('Open-source licenses')),
          onPressed: () => showLicensePage(
            context: context,
            applicationName: 'Synetheon · 智谕',
            applicationVersion: appVersion,
            applicationIcon: Padding(padding: const EdgeInsets.all(8), child: Image.asset('assets/logo.png', width: 48, height: 48)),
            applicationLegalese: '© 2026 上海谱纳创思科技有限公司\nShanghai Punovia Technology Co., Ltd.',
          ),
        ),
      ],
    );
  }
}


class _PushSettings extends StatefulWidget {
  const _PushSettings({required this.app});
  final AppController app;
  @override
  State<_PushSettings> createState() => _PushSettingsState();
}

class _PushSettingsState extends State<_PushSettings> {
  AppController get app => widget.app;
  Map<String, dynamic>? st;
  final team = TextEditingController(text: 'M2TQK4C32H');
  final keyId = TextEditingController();
  final bundle = TextEditingController(text: 'com.punovia.synetheon');
  String? keyText, keyName, msg;
  bool busy = false, msgOk = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (app.api == null) return;
    try {
      final r = ((await app.api!.post('push/status', {})) as Map).cast<String, dynamic>();
      setState(() {
        st = r;
        if (r['team_id'] != null) team.text = r['team_id'] as String;
        if (r['key_id'] != null) keyId.text = r['key_id'] as String;
        if (r['bundle_id'] != null) bundle.text = r['bundle_id'] as String;
      });
    } catch (e) {
      setState(() => msg = '$e');
    }
  }

  Future<void> _do(String what, Future<void> Function() f) async {
    setState(() {
      busy = true;
      msg = null;
    });
    try {
      await f();
      msgOk = true;
      msg = tr(what);
    } catch (e) {
      msgOk = false;
      msg = '$e'.replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => busy = false);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final configured = st?['configured'] == true;
    final devices = ((st?['devices'] as List?) ?? const []).cast<Map>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(configured ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded, size: 18, color: configured ? Palette.green : theme.hintColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                configured
                    ? tr('APNs key set · {n} device(s) registered', {'n': devices.length})
                    : tr('Needs an APNs key from your Apple Developer account (see below).'),
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FieldRow('Team ID', TextField(controller: team, decoration: dec('M2TQK4C32H'))),
        FieldRow('Key ID', TextField(controller: keyId, decoration: dec('ABCDE12345'))),
        FieldRow(
          'APNs key (.p8)',
          Row(
            children: [
              Expanded(child: Text(keyName ?? (configured ? tr('saved') : tr('none')), style: TextStyle(color: theme.hintColor))),
              OutlinedButton(
                onPressed: () async {
                  final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'p8', extensions: ['p8'])]);
                  if (f == null) return;
                  final t = await f.readAsString();
                  setState(() {
                    keyText = t;
                    keyName = f.name;
                  });
                },
                child: Text(tr('Choose…')),
              ),
            ],
          ),
        ),
        FieldRow('Bundle ID', TextField(controller: bundle, decoration: dec('com.punovia.synetheon'))),
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: busy
                  ? null
                  : () => _do('Saved', () async {
                      await app.api!.post('push/config', {'team_id': team.text, 'key_id': keyId.text, 'bundle_id': bundle.text, if (keyText != null) 'key': keyText});
                    }),
              child: Text(tr('Save')),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.notifications_active_outlined, size: 16),
              label: Text(tr('Send a test push')),
              onPressed: busy || !configured ? null : () => _do('Sent — check your devices', () async => app.api!.post('push/test', {})),
            ),
          ],
        ),
        if (msg != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(msg!, style: TextStyle(fontSize: 12.5, color: msgOk ? Palette.green : theme.colorScheme.error))),
        const SizedBox(height: 12),
        Text(tr('Devices'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        const SizedBox(height: 4),
        if (devices.isEmpty)
          Text(tr('None yet. Each iPhone or Mac registers itself when the app opens with push allowed.'), style: TextStyle(fontSize: 12, color: theme.hintColor))
        else
          for (final d in devices)
            Text('${d['name']} · ${d['platform']} · ${d['env']} · ${d['token']}', style: const TextStyle(fontSize: 12, fontFamily: 'Menlo')),
        const SizedBox(height: 6),
        Text(
          tr('This device: {s}', {'s': app.push.status == null ? tr('not registered') : app.push.status == 'registered' ? tr('registered') : app.push.status!}),
          style: TextStyle(fontSize: 12, color: theme.hintColor),
        ),
      ],
    );
  }
}
