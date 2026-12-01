// Watch from anywhere: the same app in a browser — on this computer, on the local network, or
// anywhere through an encrypted Cloudflare tunnel. Always behind the access token.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import 'setup.dart';
import 'widgets.dart';

class RemoteAccessPanel extends StatefulWidget {
  const RemoteAccessPanel({super.key, required this.app});
  final AppController app;
  @override
  State<RemoteAccessPanel> createState() => _RemoteAccessPanelState();
}

class _RemoteAccessPanelState extends State<RemoteAccessPanel> {
  AppController get app => widget.app;
  Map<String, dynamic>? s;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([String action = 'status']) async {
    if (app.api == null) {
      setState(() => error = tr('Not connected to a backend.'));
      return;
    }
    setState(() {
      busy = action != 'status';
      error = null;
    });
    try {
      s = ((await app.api!.post('/api/share/$action', {})) as Map).cast();
    } catch (e) {
      error = '$e'.replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _makeToken({bool lan = false}) async {
    final r = Random.secure();
    const abc = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final token = List.generate(28, (_) => abc[r.nextInt(abc.length)]).join();
    setState(() => busy = true);
    await app.saveSettings(mode: app.mode, remoteUrl: app.remoteUrl, token: token, port: app.port, lan: lan || app.lan, backendDir: app.backendDir);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    final st = s;
    Widget group(String title, String note, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr(title), style: AppFonts.title.copyWith(fontSize: 15, color: theme.colorScheme.onSurface, letterSpacing: 1)),
          const SizedBox(height: 3),
          Text(tr(note), style: TextStyle(fontSize: 12, color: theme.hintColor, height: 1.5)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
    if (st == null) {
      return error != null ? Text(error!, style: TextStyle(color: theme.colorScheme.error)) : const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (st['web_ready'] != true) return EmptyNote(tr('This build has no web version of the app.'));
    final tokenSet = st['token_set'] == true;
    final tunnel = (st['tunnel'] as Map?)?.cast<String, dynamic>();
    final cf = (st['cloudflared'] as Map).cast<String, dynamic>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 22),
          decoration: BoxDecoration(
            color: gold.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: gold.withValues(alpha: 0.45), width: 0.8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.shield_outlined, color: gold, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  tr('A link opens this same app in any browser — phone, tablet, another computer — and follows the team live. Whoever has the link can also act (send messages, pause, start agents), so share it only with people you trust. Every link carries the access token.'),
                  style: TextStyle(fontSize: 12.5, height: 1.65, color: theme.colorScheme.onSurface.withValues(alpha: 0.85)),
                ),
              ),
            ],
          ),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(error!, style: TextStyle(color: theme.colorScheme.error))),
        group(
          '1 · Access token',
          'Required before anything can be opened from another device.',
          tokenSet
              ? Row(children: [Icon(Icons.check_circle_outline_rounded, color: Palette.green, size: 18), const SizedBox(width: 8), Text(tr('An access token is set.'))])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FilledButton.icon(
                      icon: busy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.key_outlined, size: 18),
                      label: Text(tr('Create a token and restart the backend')),
                      onPressed: busy ? null : _makeToken,
                    ),
                    const SizedBox(height: 6),
                    Text(tr('Running agents stop with the backend; resume their session afterwards.'), style: TextStyle(fontSize: 12, color: theme.hintColor)),
                  ],
                ),
        ),
        group(
          '2 · On the local network',
          'Phones and computers on the same Wi-Fi.',
          st['lan'] != null
              ? _LinkRow(url: st['lan'] as String)
              : OutlinedButton.icon(
                  icon: const Icon(Icons.wifi_rounded, size: 16),
                  label: Text(tr('Allow LAN access (restarts the backend)')),
                  onPressed: busy ? null : () => _makeToken(lan: true),
                ),
        ),
        group(
          '3 · From anywhere on the internet',
          'An encrypted Cloudflare tunnel gives a temporary https address. It closes when you stop it or quit the app.',
          !tokenSet
              ? Text(tr('Set an access token first (step 1).'), style: TextStyle(color: theme.hintColor))
              : cf['installed'] != true
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Install cloudflared once (free, from Cloudflare), then check again:'), style: const TextStyle(fontSize: 13)),
                    const SizedBox(height: 8),
                    CommandBlock(cf['install'] as String),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: busy ? null : _load, child: Text(tr('Check again'))),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (tunnel?['url'] != null) ...[_LinkRow(url: tunnel!['url'] as String), const SizedBox(height: 10)],
                    if (tunnel?['error'] != null) ...[Text('${tunnel!['error']}', style: TextStyle(color: theme.colorScheme.error, fontSize: 12)), const SizedBox(height: 8)],
                    tunnel?['running'] == true
                        ? OutlinedButton.icon(
                            style: AppButtons.outlinedColored(Palette.red),
                            icon: const Icon(Icons.link_off_rounded, size: 16),
                            label: Text(tr('Stop sharing')),
                            onPressed: busy ? null : () => _load('stop'),
                          )
                        : FilledButton.icon(
                            icon: busy ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.public_rounded, size: 18),
                            label: Text(busy ? tr('Opening the tunnel…') : tr('Create a public link')),
                            onPressed: busy ? null : () => _load('start'),
                          ),
                  ],
                ),
        ),
        group('On this computer', 'The same app in your own browser.', _LinkRow(url: st['local'] as String)),
      ],
    );
  }
}

class _LinkRow extends StatefulWidget {
  const _LinkRow({required this.url});
  final String url;
  @override
  State<_LinkRow> createState() => _LinkRowState();
}

class _LinkRowState extends State<_LinkRow> {
  bool copied = false;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The token stays out of sight on screen; it is in what gets copied or opened
    final shown = widget.url.replaceAll(RegExp(r'token=[^&]+'), 'token=••••••');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.input), border: Border.all(color: theme.dividerColor, width: 0.8)),
      child: Row(
        children: [
          Expanded(child: SelectableText(shown, style: const TextStyle(fontFamily: 'Menlo', fontSize: 12.5))),
          TextButton.icon(
            icon: Icon(copied ? Icons.check_rounded : Icons.content_copy_outlined, size: 15),
            label: Text(copied ? tr('Copied') : tr('Copy link')),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.url));
              setState(() => copied = true);
              Future.delayed(const Duration(seconds: 2), () {
                if (mounted) setState(() => copied = false);
              });
            },
          ),
          IconButton(tooltip: tr('Open in browser'), icon: const Icon(Icons.open_in_new_rounded, size: 16), onPressed: () => launchUrl(Uri.parse(widget.url), mode: LaunchMode.externalApplication)),
        ],
      ),
    );
  }
}
