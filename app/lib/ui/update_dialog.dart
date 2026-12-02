// The update dialog (Medivia's app_update_dialog): what is new, then in the same dialog the
// download with byte progress, the checksum, and "Install and restart". A forced update cannot
// be dismissed; "Later" hides this version for 24 hours.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import '../core/update.dart';
import '../core/version.dart';
import 'style.dart';

String _t(String zh, String en) => I18n.lang == 'zh' ? zh : en;

/// The quiet check a few seconds after launch (release builds only).
Future<void> checkForUpdatesQuietly(BuildContext context, AppController app) async {
  if (kDebugMode || !updatesSupported) return;
  final service = AppUpdateService(app.prefs);
  final remote = await service.checkQuietly();
  if (remote == null || !context.mounted) return;
  await showUpdateDialog(context, app, remote, service);
}

/// Settings → About → "Check for updates".
Future<void> checkForUpdatesManually(BuildContext context, AppController app) async {
  final service = AppUpdateService(app.prefs);
  app.toast(_t('正在检查更新…', 'Checking for updates…'));
  final remote = await service.fetch();
  if (!context.mounted) return;
  if (remote == null) {
    app.toast(_t('无法连接更新服务器，请检查网络后重试', 'Could not reach the update server. Check your network and try again.'), ToastKind.warn);
  } else if (!isNewer(remote)) {
    app.toast(_t('已是最新版本（$appVersion）', 'You have the latest version ($appVersion)'), ToastKind.ok);
  } else {
    await showUpdateDialog(context, app, remote, service);
  }
}

Future<void> showUpdateDialog(BuildContext context, AppController app, AppVersionInfo info, AppUpdateService service) {
  final force = mustUpdate(info);
  return showDialog<void>(
    context: context,
    barrierDismissible: !force,
    builder: (_) => PopScope(canPop: !force, child: _UpdateDialog(app: app, info: info, service: service, force: force)),
  );
}

enum _Stage { info, downloading, verifying, ready, installing, failed }

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.app, required this.info, required this.service, required this.force});
  final AppController app;
  final AppVersionInfo info;
  final AppUpdateService service;
  final bool force;
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  _Stage stage = _Stage.info;
  int received = 0, total = -1;
  String error = '';
  DownloadedUpdate? file;
  UpdateDownloader? downloader;

  @override
  void dispose() {
    if (stage == _Stage.downloading) downloader?.cancel();
    super.dispose();
  }

  String _message(Object e) => e is UpdateException ? _t(e.zh, e.en) : '$e';

  Future<void> _download() async {
    setState(() {
      stage = _Stage.downloading;
      received = 0;
      total = -1;
      error = '';
    });
    final d = downloader = updateDownloader();
    try {
      final f = await d.download(
        requestedVersion: widget.info.latestVersion,
        onProgress: (r, t) {
          if (mounted) {
            setState(() {
              received = r;
              total = t;
            });
          }
        },
        onVerifying: () {
          if (mounted) setState(() => stage = _Stage.verifying);
        },
      );
      if (mounted) {
        setState(() {
          file = f;
          stage = _Stage.ready;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = _message(e);
          stage = _Stage.failed;
        });
      }
    }
  }

  Future<void> _install() async {
    setState(() => stage = _Stage.installing);
    try {
      // Stops the backend and the agents it started, then this app quits and the new one opens
      await installUpdate(file!, widget.app.shutdown);
    } catch (e) {
      if (!mounted) return;
      final redownload = e is UpdateException && e.redownload;
      setState(() {
        error = _message(e);
        stage = _Stage.failed;
        if (redownload) file = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gold = AppColors.accent(context);
    final info = widget.info;
    final zh = I18n.lang == 'zh';
    final title = (zh ? info.title : info.titleEn).trim();
    final notes = (zh ? info.releaseNotes : (info.releaseNotesEn.isNotEmpty ? info.releaseNotesEn : info.releaseNotes))
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final busy = stage == _Stage.downloading || stage == _Stage.verifying || stage == _Stage.installing;
    final mb = (int n) => (n / 1048576).toStringAsFixed(1);
    final running = widget.app.state?.slots.where((s) => s.online).length ?? 0;

    Widget progress() {
      final value = total > 0 ? received / total : null;
      final label = switch (stage) {
        _Stage.verifying => _t('正在校验安装包…', 'Verifying the package…'),
        _Stage.installing => _t('正在安装，智谕将自动重新打开…', 'Installing; Synetheon will reopen by itself…'),
        _ => total > 0 ? '${mb(received)} / ${mb(total)} MB' : '${mb(received)} MB',
      };
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LinearProgressIndicator(value: stage == _Stage.downloading ? value : null, color: gold, minHeight: 4),
        const SizedBox(height: 8),
        Text(label, style: TextStyle(fontSize: 12, color: theme.hintColor)),
      ]);
    }

    return AlertDialog(
      title: Text(title.isNotEmpty ? title : _t('智谕 ${info.latestVersion} 已发布', 'Synetheon ${info.latestVersion} is available')),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(_t('当前版本 $appVersion → 新版本 ${info.latestVersion}', 'This version $appVersion → new version ${info.latestVersion}'),
                style: TextStyle(fontSize: 12.5, color: gold, letterSpacing: .5)),
            if (widget.force) ...[
              const SizedBox(height: 8),
              Text(_t('此版本需要更新后才能继续使用。', 'This version must be updated to keep using Synetheon.'),
                  style: TextStyle(fontSize: 13, color: AppColors.danger)),
            ],
            const SizedBox(height: 12),
            for (final n in notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('·  ', style: TextStyle(color: gold)),
                  Expanded(child: Text(n.replaceFirst(RegExp(r'^\d+[.、]\s*'), ''), style: const TextStyle(fontSize: 13.5, height: 1.5))),
                ]),
              ),
            if (stage != _Stage.info && stage != _Stage.failed) ...[const SizedBox(height: 12), progress()],
            if (stage == _Stage.ready) ...[
              const SizedBox(height: 12),
              Text(
                running > 0
                    ? _t('安装会关闭智谕并停止正在工作的 $running 位成员；重新打开后可从活动记录继续。',
                        'Installing closes Synetheon and stops the $running members at work; you can carry on from the activity log after it reopens.')
                    : _t('安装完成后智谕会自动重新打开，项目与设置不受影响。', 'Synetheon reopens by itself after installing; projects and settings are kept.'),
                style: TextStyle(fontSize: 12.5, color: theme.hintColor),
              ),
            ],
            if (stage == _Stage.failed) ...[
              const SizedBox(height: 12),
              Text(error, style: TextStyle(fontSize: 13, color: AppColors.danger)),
            ],
          ]),
        ),
      ),
      actions: [
        if (!widget.force && !busy)
          TextButton(
            onPressed: () async {
              downloader?.cancel();
              await widget.service.dismiss(info);
              if (context.mounted) Navigator.of(context).pop();
            },
            child: Text(_t('稍后再说', 'Later')),
          ),
        if (stage == _Stage.downloading && !widget.force)
          TextButton(
            onPressed: () {
              downloader?.cancel();
              setState(() => stage = _Stage.info);
            },
            child: Text(_t('取消下载', 'Cancel')),
          ),
        if (stage == _Stage.info)
          FilledButton(onPressed: _download, child: Text(_t('立即更新', 'Update now'))),
        if (stage == _Stage.failed)
          FilledButton(onPressed: file != null ? _install : _download, child: Text(_t('重试', 'Retry'))),
        if (stage == _Stage.ready)
          FilledButton(onPressed: _install, child: Text(_t('安装并重启应用', 'Install and restart'))),
      ],
    );
  }
}
