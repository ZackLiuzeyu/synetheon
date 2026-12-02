// Downloading and installing an update on the desktop (Medivia's AppUpdateDownloadService and
// AppUpdateInstaller, for an app outside the App Sandbox):
//   macOS    the ZIP of the signed, notarized app (latest.json mac.updatePackage): unpacked with
//            ditto; it must hold exactly one .app with this bundle id, a higher version, the same
//            Apple team's signature and pass Gatekeeper. It replaces this app where it is (the old
//            one kept until the swap succeeded), then this process quits and the new one opens.
//   Windows  installed copy (Inno Setup, unins000.exe next to the exe): the new installer runs
//            silently into this same folder once the app has quit, then starts it again — the same
//            overwrite as on the Mac. Portable copy: the portable ZIP replaces the folder.
//   Linux    the tar.gz replaces the program folder (rollback kept until the new one is in place).
// Every package comes from the site's latest.json, over HTTPS from punovia.cn / punovia.com only,
// and must match the SHA-256 there — checked after download and again right before installing.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'update.dart' show compareVersions, manifestPath, updateOrigins;

const allowedHosts = {'punovia.cn', 'www.punovia.cn', 'punovia.com', 'www.punovia.com'};

class UpdateException implements Exception {
  const UpdateException(this.zh, this.en, {this.redownload = false});
  final String zh, en;

  /// The downloaded file is gone or changed: download again.
  final bool redownload;
  @override
  String toString() => en;
}

class DownloadedUpdate {
  const DownloadedUpdate(this.file, this.kind, this.version, this.sha256);
  final File file;

  /// mac-zip · windows-installer · windows-portable · linux-tar
  final String kind;
  final String version;
  final String sha256;
}

bool get updatesSupported => Platform.isMacOS || Platform.isWindows || Platform.isLinux;

String? updatePlatformKey() =>
    Platform.isMacOS ? 'mac' : Platform.isWindows ? 'windows' : Platform.isLinux ? 'linux' : null;

/// This copy on Windows was installed by the Inno Setup installer (rather than unpacked from the ZIP).
bool get windowsInstalled => File('${File(Platform.resolvedExecutable).parent.path}\\unins000.exe').existsSync();

Future<String> _sha256(File f) async => (await sha256.bind(f.openRead()).first).toString();

class UpdateDownloader {
  UpdateDownloader({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _client.close();
  }

  void _check() {
    if (_cancelled) throw const UpdateException('已取消下载', 'Download cancelled');
  }

  Future<(Map, Uri)> _manifest() async {
    for (final origin in updateOrigins) {
      try {
        final uri = Uri.parse('$origin$manifestPath');
        final res = await _client.get(uri, headers: {'Cache-Control': 'no-cache'}).timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) return (jsonDecode(utf8.decode(res.bodyBytes)) as Map, uri);
      } catch (_) {
        _check();
      }
    }
    throw const UpdateException('无法获取官网安装包清单，请稍后重试', 'Could not get the release list from the website. Try again later.');
  }

  /// The package for this computer, downloaded and verified. A complete earlier download is reused.
  Future<DownloadedUpdate> download({
    required String requestedVersion,
    required void Function(int received, int total) onProgress,
    void Function()? onVerifying,
  }) async {
    final (manifest, base) = await _manifest();
    _check();
    final key = updatePlatformKey();
    final data = (manifest['platforms'] as Map?)?[key];
    if (data is! Map || data['available'] != true) {
      throw const UpdateException('官网暂未提供当前平台的安装包', 'The website has no package for this platform yet');
    }
    Map package;
    String kind;
    if (Platform.isMacOS) {
      final u = data['updatePackage'];
      if (u is! Map || u['available'] != true) {
        throw const UpdateException('官网暂未提供 Mac 应用内更新包，请从官网下载 DMG 安装',
            'The website has no in-app update package for Mac yet; install the DMG from the website');
      }
      (package, kind) = (u, 'mac-zip');
    } else if (Platform.isWindows) {
      if (windowsInstalled) {
        (package, kind) = (data, 'windows-installer');
      } else {
        final p = data['portable'];
        if (p is! Map || p['available'] != true) {
          throw const UpdateException('官网暂未提供免安装版更新包', 'The website has no portable package yet');
        }
        (package, kind) = (p, 'windows-portable');
      }
    } else {
      final arch = (await Process.run('uname', ['-m'])).stdout.toString().trim();
      if (!['x86_64', 'amd64'].contains(arch)) {
        throw const UpdateException('官网暂未提供当前 Linux 架构的安装包', 'There is no package for this Linux architecture');
      }
      (package, kind) = (data, 'linux-tar');
    }
    final version = package['version']?.toString() ?? data['version']?.toString() ?? '';
    if (compareVersions(version, requestedVersion) < 0) {
      throw const UpdateException('官网安装包尚未发布到提示的版本，请稍后重试', 'The website does not have this version yet. Try again later.');
    }
    final checksum = package['sha256']?.toString().toLowerCase() ?? '';
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(checksum)) {
      throw const UpdateException('官网安装包缺少有效校验信息，暂不能安装', 'The package has no valid checksum; it cannot be installed');
    }
    final url = base.resolve(package['url']?.toString() ?? '');
    if (url.scheme != 'https' || !allowedHosts.contains(url.host)) {
      throw const UpdateException('官网安装包地址无效', 'The package address is not on the official website');
    }
    final ext = {'mac-zip': 'zip', 'windows-installer': 'exe', 'windows-portable': 'zip', 'linux-tar': 'tar.gz'}[kind]!;
    if (!url.path.toLowerCase().endsWith('.$ext')) {
      throw const UpdateException('官网安装包格式不适用于当前平台', 'The package format does not fit this platform');
    }
    final dir = Directory('${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}app_updates');
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}$checksum.$ext');
    if (await file.exists() && await _sha256(file) == checksum) {
      final n = await file.length();
      onProgress(n, n);
      return DownloadedUpdate(file, kind, version, checksum);
    }
    final part = File('${file.path}.part');
    IOSink? sink;
    try {
      var res = await _client.send(http.Request('GET', url)..followRedirects = false).timeout(const Duration(seconds: 20));
      // Redirects only to the official HTTPS hosts, so a web page is never saved as the package
      for (var i = 0; res.isRedirect && i < 5; i++) {
        final loc = res.headers['location'];
        await res.stream.drain<void>();
        if (loc == null) throw const UpdateException('安装包跳转地址无效', 'Invalid redirect');
        final next = res.request!.url.resolve(loc);
        if (next.scheme != 'https' || !allowedHosts.contains(next.host)) {
          throw const UpdateException('安装包跳转到了非官方下载地址', 'The download redirected away from the official website');
        }
        res = await _client.send(http.Request('GET', next)..followRedirects = false).timeout(const Duration(seconds: 20));
      }
      if (res.statusCode != 200) throw const UpdateException('安装包下载失败，请重试', 'The download failed. Try again.');
      final total = res.contentLength ?? -1;
      var received = 0;
      var last = DateTime.fromMillisecondsSinceEpoch(0);
      sink = part.openWrite();
      await for (final chunk in res.stream.timeout(const Duration(seconds: 30))) {
        _check();
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(last).inMilliseconds >= 80) {
          onProgress(received, total);
          last = now;
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      _check();
      if (received == 0 || (total >= 0 && received != total)) {
        throw const UpdateException('安装包下载不完整，请重试', 'The download is incomplete. Try again.');
      }
      onProgress(received, total);
      onVerifying?.call();
      if (await _sha256(part) != checksum) {
        throw const UpdateException('安装包校验失败，请重新下载', 'The package failed its checksum. Download it again.');
      }
      await part.rename(file.path);
      return DownloadedUpdate(file, kind, version, checksum);
    } on UpdateException {
      rethrow;
    } catch (e) {
      _check();
      throw UpdateException('下载中断：$e', 'The download stopped: $e');
    } finally {
      await sink?.close();
      if (await part.exists()) await part.delete();
    }
  }
}

UpdateDownloader updateDownloader() => UpdateDownloader();

/// Install [u] over this copy and relaunch. [beforeQuit] stops the backend and its agents first.
/// Returns only on failure (throws); on success this process exits.
Future<void> installUpdate(DownloadedUpdate u, Future<void> Function() beforeQuit) async {
  if (!await u.file.exists()) {
    throw const UpdateException('安装包已被移除，请重新下载', 'The package was removed. Download it again.', redownload: true);
  }
  if (await _sha256(u.file) != u.sha256) {
    throw const UpdateException('安装包已变化，请重新下载', 'The package has changed. Download it again.', redownload: true);
  }
  switch (u.kind) {
    case 'mac-zip':
      await _installMac(u, beforeQuit);
    case 'windows-installer':
    case 'windows-portable':
      await _installWindows(u, beforeQuit);
    case 'linux-tar':
      await _installLinux(u, beforeQuit);
    default:
      throw const UpdateException('此平台不支持应用内更新', 'In-app updates are not available on this platform');
  }
}

Future<String> _run(String exe, List<String> args) async {
  final r = await Process.run(exe, args);
  if (r.exitCode != 0) throw ProcessException(exe, args, '${r.stderr}'.trim(), r.exitCode);
  return '${r.stdout}${r.stderr}';
}

Future<String> _plist(String app, String key) async =>
    (await _run('/usr/libexec/PlistBuddy', ['-c', 'Print :$key', '$app/Contents/Info.plist'])).trim();

Future<void> _installMac(DownloadedUpdate u, Future<void> Function() beforeQuit) async {
  // …/Synetheon.app/Contents/MacOS/Synetheon → the bundle
  final current = File(Platform.resolvedExecutable).parent.parent.parent.path;
  if (!current.endsWith('.app')) throw const UpdateException('无法确定当前应用位置', 'Could not find this app on disk');
  final folder = Directory(current).parent.path;
  final work = Directory('${u.file.parent.path}/extract-${DateTime.now().microsecondsSinceEpoch}');
  await work.create(recursive: true);
  try {
    try {
      await _run('/usr/bin/ditto', ['-x', '-k', u.file.path, work.path]);
    } catch (_) {
      throw const UpdateException('新版应用解包失败', 'Could not unpack the new version');
    }
    final apps = work.listSync().whereType<Directory>().where((d) => d.path.endsWith('.app')).toList();
    if (apps.length != 1) throw const UpdateException('更新包没有唯一的应用程序', 'The update package must hold exactly one app');
    final fresh = apps.single.path;
    final id = await _plist(current, 'CFBundleIdentifier');
    if (await _plist(fresh, 'CFBundleIdentifier') != id) {
      throw const UpdateException('更新包不是智谕', 'The package is not Synetheon');
    }
    final v = await _plist(fresh, 'CFBundleShortVersionString');
    final b = int.tryParse(await _plist(fresh, 'CFBundleVersion')) ?? 0;
    final cv = await _plist(current, 'CFBundleShortVersionString');
    final cb = int.tryParse(await _plist(current, 'CFBundleVersion')) ?? 0;
    if (compareVersions(v, u.version) < 0 || !(compareVersions(v, cv) > 0 || (compareVersions(v, cv) == 0 && b > cb))) {
      throw const UpdateException('更新包的版本不高于当前版本', 'The package is not newer than this version');
    }
    // Same Apple team as this copy, and accepted by Gatekeeper (signed and notarized)
    String team;
    try {
      team = RegExp(r'TeamIdentifier=(\w+)').firstMatch(await _run('/usr/bin/codesign', ['-dv', '--verbose=2', current]))?.group(1) ?? '';
    } catch (_) {
      team = '';
    }
    if (team.isEmpty || team == 'not') {
      throw const UpdateException('当前应用没有可用于自动更新的发行签名，请从官网下载安装', 'This copy has no release signature for updates; install from the website');
    }
    try {
      await _run('/usr/bin/codesign', ['--verify', '--deep', '--strict', '-R=anchor apple generic and identifier "$id" and certificate leaf[subject.OU] = "$team"', fresh]);
      await _run('/usr/sbin/spctl', ['-a', '-t', 'exec', fresh]);
    } catch (_) {
      throw const UpdateException('新版应用的签名校验未通过，已保留当前版本', 'The new version failed its signature check; this version is kept');
    }
    if (!await _writable(folder)) {
      throw const UpdateException('没有权限替换当前位置的智谕，请从官网下载 DMG 安装', 'No permission to replace Synetheon where it is; install the DMG from the website');
    }
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final staging = '$folder/.synetheon-update-$stamp.app';
    final rollback = '$folder/.synetheon-previous-$stamp.app';
    try {
      await _run('/usr/bin/ditto', [fresh, staging]);
      await Process.run('/usr/bin/xattr', ['-dr', 'com.apple.quarantine', staging]);
      await Directory(current).rename(rollback);
      try {
        await Directory(staging).rename(current);
      } catch (_) {
        await Directory(rollback).rename(current);
        rethrow;
      }
    } catch (e) {
      if (await Directory(staging).exists()) await Directory(staging).delete(recursive: true);
      if (e is UpdateException) rethrow;
      throw UpdateException('替换应用失败：$e', 'Could not replace the app: $e');
    }
    await beforeQuit();
    // Like Sparkle: quit first, then open the new copy from the same place (a second instance
    // started while this one runs would get its own Dock icon)
    await Process.start('/bin/sh', [
      '-c',
      'i=0; while kill -0 "\$1" 2>/dev/null && [ \$i -lt 300 ]; do sleep 0.1; i=\$((i+1)); done; /bin/rm -rf -- "\$3"; /usr/bin/open "\$2"',
      'relaunch', '$pid', current, rollback,
    ], mode: ProcessStartMode.detached);
    exit(0);
  } finally {
    if (await work.exists()) await work.delete(recursive: true);
  }
}

Future<bool> _writable(String folder) async {
  final probe = File('$folder/.synetheon-write-test-${DateTime.now().microsecondsSinceEpoch}');
  try {
    await probe.writeAsString('');
    await probe.delete();
    return true;
  } catch (_) {
    return false;
  }
}

/// Runs after this process has quit: waits for it and for the backend it started (bun.exe inside
/// the program folder), then installs and starts the app again.
const _windowsScript = r'''
param([int]$OldPid, [string]$Kind, [string]$Package, [string]$Dir, [string]$ExeName)
$ErrorActionPreference = 'Continue'
$log = Join-Path (Split-Path $Package) 'install.log'
function Log($m) { Add-Content -Path $log -Value ("{0:s} {1}" -f (Get-Date), $m) }
Log "update $Kind into $Dir"
Wait-Process -Id $OldPid -Timeout 60 -ErrorAction SilentlyContinue
for ($i = 0; $i -lt 40; $i++) {
  $left = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($Dir, [StringComparison]::OrdinalIgnoreCase) }
  if (-not $left) { break }
  Start-Sleep -Milliseconds 250
}
Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($Dir, [StringComparison]::OrdinalIgnoreCase) } | Stop-Process -Force -ErrorAction SilentlyContinue
$exe = Join-Path $Dir $ExeName
if ($Kind -eq 'windows-installer') {
  $p = Start-Process -FilePath $Package -ArgumentList @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CLOSEAPPLICATIONS', "/DIR=`"$Dir`"", "/LOG=`"$log.setup`"") -Wait -PassThru
  Log "installer exited $($p.ExitCode)"
} else {
  $staging = "$Dir.update-staging"; $rollback = "$Dir.update-rollback"
  Remove-Item -LiteralPath $staging, $rollback -Recurse -Force -ErrorAction SilentlyContinue
  try {
    Expand-Archive -LiteralPath $Package -DestinationPath $staging -Force
    $src = $staging
    if (-not (Test-Path (Join-Path $src $ExeName))) { $src = (Get-ChildItem -LiteralPath $staging -Directory | Select-Object -First 1).FullName }
    if (-not (Test-Path (Join-Path $src $ExeName))) { throw "no $ExeName in the package" }
    Move-Item -LiteralPath $Dir -Destination $rollback
    try { Move-Item -LiteralPath $src -Destination $Dir } catch { Move-Item -LiteralPath $rollback -Destination $Dir; throw }
    Remove-Item -LiteralPath $rollback, $staging -Recurse -Force -ErrorAction SilentlyContinue
    Log "portable folder replaced"
  } catch { Log "portable update failed: $_" }
}
Start-Process -FilePath $exe
''';

Future<void> _installWindows(DownloadedUpdate u, Future<void> Function() beforeQuit) async {
  final exe = File(Platform.resolvedExecutable);
  final dir = exe.parent.path;
  if (u.kind == 'windows-portable' && !await _writable(Directory(dir).parent.path)) {
    throw const UpdateException('没有权限替换当前文件夹，请从官网下载新版', 'No permission to replace this folder; download the new version from the website');
  }
  final script = File('${u.file.parent.path}\\install-update.ps1');
  // UTF-8 with BOM: Windows PowerShell 5 reads a BOM-less script in the ANSI code page
  await script.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(_windowsScript)], flush: true);
  await beforeQuit();
  await Process.start('powershell.exe', [
    '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden',
    '-File', script.path,
    '-OldPid', '$pid', '-Kind', u.kind, '-Package', u.file.path, '-Dir', dir, '-ExeName', exe.uri.pathSegments.last,
  ], mode: ProcessStartMode.detached);
  exit(0);
}

Future<void> _installLinux(DownloadedUpdate u, Future<void> Function() beforeQuit) async {
  final target = File(Platform.resolvedExecutable).parent;
  final name = File(Platform.resolvedExecutable).uri.pathSegments.last;
  final staging = Directory('${target.path}.update-staging');
  final rollback = Directory('${target.path}.update-rollback');
  for (final d in [staging, rollback]) {
    if (await d.exists()) await d.delete(recursive: true);
  }
  await staging.create();
  var replaced = false;
  try {
    final listing = await Process.run('tar', ['-tzf', u.file.path]);
    if (listing.exitCode != 0 ||
        '${listing.stdout}'.split('\n').any((n) => n.startsWith('/') || n.split('/').contains('..'))) {
      throw const UpdateException('安装包目录结构无效', 'The package layout is invalid');
    }
    if ((await Process.run('tar', ['-xzf', u.file.path, '-C', staging.path])).exitCode != 0) {
      throw const UpdateException('安装包解压失败', 'Could not unpack the package');
    }
    // The archive holds one folder (synetheon-linux-x64/) or the files themselves
    var src = staging;
    if (!await File('${src.path}/$name').exists()) {
      final inner = staging.listSync().whereType<Directory>().toList();
      if (inner.length == 1) src = inner.single;
    }
    if (!await File('${src.path}/$name').exists()) throw const UpdateException('安装包内容不完整', 'The package is incomplete');
    await target.rename(rollback.path);
    try {
      await src.rename(target.path);
      replaced = true;
    } catch (_) {
      await rollback.rename(target.path);
      rethrow;
    }
    await beforeQuit();
    // The running process still maps libraries from the old folder: remove it only after exit
    await Process.start('/bin/sh', [
      '-c',
      'i=0; while kill -0 "\$1" 2>/dev/null && [ \$i -lt 150 ]; do sleep 0.2; i=\$((i+1)); done; /bin/rm -rf -- "\$3" "\$4"; exec "\$2"',
      'relaunch', '$pid', '${target.path}/$name', rollback.path, staging.path,
    ], mode: ProcessStartMode.detached);
    exit(0);
  } finally {
    if (!replaced && await staging.exists()) await staging.delete(recursive: true);
  }
}
