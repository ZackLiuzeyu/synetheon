import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'backend.dart';

class LocalBackendImpl implements LocalBackend {
  Process? _proc;
  BackendStatus _status = BackendStatus.stopped;
  String? _error;
  String? _dir;
  final List<String> _log = [];
  void Function()? _onChange;
  bool _stopping = false;

  @override
  bool get supported => Platform.isMacOS || Platform.isLinux || Platform.isWindows;
  @override
  BackendStatus get status => supported ? _status : BackendStatus.unsupported;
  @override
  String? get error => _error;
  @override
  String? get resolvedDir => _dir;
  @override
  List<String> get log => List.unmodifiable(_log);
  @override
  set onChange(void Function()? f) => _onChange = f;

  void _set(BackendStatus s, [String? err]) {
    _status = s;
    _error = err;
    _onChange?.call();
  }

  void _append(String line) {
    _log.add(line);
    if (_log.length > 800) _log.removeRange(0, _log.length - 800);
    _onChange?.call();
  }

  static bool _isBackend(String dir) => File('$dir/dashboard/server.ts').existsSync();

  /// Bundled copy (macOS: Contents/Resources/backend; Windows/Linux: `backend/` next to
  /// the executable), then any `backend/` next to an ancestor of the executable (a dev
  /// build inside this repository).
  String? _findBackend(String override) {
    if (override.isNotEmpty) return _isBackend(override) ? override : null;
    final exe = File(Platform.resolvedExecutable).parent;
    final bundled = '${exe.parent.path}/Resources/backend';
    if (_isBackend(bundled)) return bundled;
    Directory d = exe;
    for (var i = 0; i < 12; i++) {
      final c = '${d.path}/backend';
      if (_isBackend(c)) return c;
      if (d.parent.path == d.path) break;
      d = d.parent;
    }
    return null;
  }

  /// GUI apps start with a minimal PATH; agents need the user's (claude, codex, node…).
  static Future<String> _loginPath() async {
    final fallback = Platform.environment['PATH'] ?? '/usr/bin:/bin';
    if (Platform.isWindows) return fallback;
    final shell = Platform.environment['SHELL'] ?? '/bin/zsh';
    try {
      final r = await Process.run(shell, ['-ilc', 'printf "__PATH__%s__END__" "\$PATH"']).timeout(const Duration(seconds: 8));
      final m = RegExp(r'__PATH__(.*)__END__', dotAll: true).firstMatch('${r.stdout}');
      if (m != null && m[1]!.isNotEmpty) return m[1]!;
    } catch (_) {}
    final home = Platform.environment['HOME'] ?? '';
    return ['$home/.bun/bin', '$home/.local/bin', '$home/.npm-global/bin', '/opt/homebrew/bin', '/usr/local/bin', fallback].join(':');
  }

  static String get _sep => Platform.isWindows ? ';' : ':';

  String? _findBun(String path) {
    final exe = File(Platform.resolvedExecutable).parent;
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';
    final ext = Platform.isWindows ? '.exe' : '';
    final candidates = [
      '${exe.parent.path}/Resources/bun/bun',
      '${exe.path}/bun/bun$ext',
      for (final p in path.split(_sep)) '$p/bun$ext',
      '$home/.bun/bin/bun$ext',
      '$home/.local/share/multiagents/bin/bun',
      '/opt/homebrew/bin/bun',
      '/usr/local/bin/bun',
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return c;
    }
    return null;
  }

  Future<File> _pidFile() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return File('${dir.path}/backend.pid');
  }

  Future<bool> _answers(int port) async {
    try {
      final c = HttpClient()..connectionTimeout = const Duration(seconds: 2);
      final req = await c.getUrl(Uri.parse('http://127.0.0.1:$port/api/broker'));
      final res = await req.close().timeout(const Duration(seconds: 3));
      await res.drain<void>();
      c.close(force: true);
      // 401 = a server with a token: still a dashboard server
      return res.statusCode == 200 || res.statusCode == 401;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> start(BackendOptions o) async {
    if (!supported || _proc != null || _status == BackendStatus.starting) return;
    _set(BackendStatus.starting);

    // A server already on the port (a previous run of this app, or `multiagents web`) is reused
    if (await _answers(o.port)) {
      _append('[app] A dashboard server already answers on port ${o.port}; using it.');
      _set(BackendStatus.external);
      return;
    }

    _dir = _findBackend(o.backendDir);
    if (_dir == null) {
      _set(BackendStatus.failed, 'Backend folder not found (expected dashboard/server.ts)');
      return;
    }
    final path = await _loginPath();
    final bun = _findBun(path);
    if (bun == null) {
      _set(BackendStatus.failed, 'bun was not found. Install bun or set the backend folder in Settings.');
      return;
    }
    if (o.lan && o.token.isEmpty) {
      _set(BackendStatus.failed, 'LAN access needs an access token');
      return;
    }

    final env = Map<String, String>.from(Platform.environment);
    // Windows has no HOME: the backend builds ~/.multiagents from it, and without it 1.0.0 kept the
    // sessions database inside the program folder (backend\undefined\.multiagents). Use the
    // profile folder, and move data left in the program folder there once.
    if (Platform.isWindows && (env['HOME'] ?? '').isEmpty) {
      final profile = env['USERPROFILE'] ?? '';
      if (profile.isNotEmpty) {
        env['HOME'] = profile;
        _adoptLegacyData(profile);
      }
    }
    // Windows names it "Path"; the copy is case-sensitive, so drop it before setting PATH
    if (Platform.isWindows) env.removeWhere((k, _) => k.toUpperCase() == 'PATH');
    env
      ..['PATH'] = '${File(bun).parent.path}$_sep$path'
      ..['MULTIAGENTS_NO_OPEN'] = '1'
      // Quitting the app also stops the broker when nothing else uses it (no background process left)
      ..['MULTIAGENTS_STOP_BROKER_ON_EXIT'] = '1'
      ..['MULTIAGENTS_WEB_PORT'] = '${o.port}'
      ..['MULTIAGENTS_WEB_HOST'] = o.lan ? '0.0.0.0' : '127.0.0.1'
      ..remove('MULTIAGENTS_WEB_TOKEN');
    if (o.token.isNotEmpty) env['MULTIAGENTS_WEB_TOKEN'] = o.token;

    _append('[app] $bun dashboard/server.ts  (cwd $_dir, port ${o.port}${o.lan ? ', LAN' : ''})');
    try {
      final p = await Process.start(bun, ['dashboard/server.ts'], workingDirectory: _dir, environment: env);
      _proc = p;
      (await _pidFile()).writeAsStringSync('${p.pid}');
      for (final s in [p.stdout, p.stderr]) {
        s.transform(utf8.decoder).transform(const LineSplitter()).listen(_append);
      }
      unawaited(
        p.exitCode.then((code) {
          _proc = null;
          _append('[app] backend exited with code $code');
          if (_stopping) {
            _set(BackendStatus.stopped);
          } else {
            _set(BackendStatus.failed, 'The backend exited (code $code). See the backend log.');
          }
        }),
      );
    } catch (e) {
      _set(BackendStatus.failed, '$e');
      return;
    }

    for (var i = 0; i < 60 && _proc != null; i++) {
      if (await _answers(o.port)) {
        _set(BackendStatus.running);
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (_proc != null) _set(BackendStatus.failed, 'The backend did not answer within 30s');
  }

  @override
  Future<void> stop() async {
    _stopping = true;
    try {
      final p = _proc;
      if (p != null) {
        // SIGTERM: the server stops the agents it launched, then exits
        p.kill(ProcessSignal.sigterm);
        await p.exitCode.timeout(
          const Duration(seconds: 8),
          onTimeout: () {
            p.kill(ProcessSignal.sigkill);
            return -9;
          },
        );
      } else if (_status == BackendStatus.external) {
        // An orphan from an earlier run of this app is ours to stop; anyone else's is not
        final f = await _pidFile();
        final pid = f.existsSync() ? int.tryParse(f.readAsStringSync().trim()) : null;
        if (pid != null && await _isOurServer(pid)) {
          Process.killPid(pid, ProcessSignal.sigterm);
          _append('[app] stopped backend from an earlier run (pid $pid)');
        } else {
          _append('[app] the server on this port was not started by this app; leaving it running');
        }
      }
      final f = await _pidFile();
      if (f.existsSync()) f.deleteSync();
      _proc = null;
      _set(BackendStatus.stopped);
    } finally {
      _stopping = false;
    }
  }

  /// 1.0.0 on Windows wrote its data under <backend>\undefined\.multiagents (HOME unset).
  void _adoptLegacyData(String profile) {
    try {
      final legacy = Directory('$_dir${Platform.pathSeparator}undefined${Platform.pathSeparator}.multiagents');
      final target = Directory('$profile${Platform.pathSeparator}.multiagents');
      if (!legacy.existsSync() || target.existsSync()) return;
      try {
        legacy.renameSync(target.path);
      } on FileSystemException {
        _copyTree(legacy, target);
      }
      _append('[app] moved data from ${legacy.path} to ${target.path}');
    } catch (e) {
      _append('[app] could not move data from the program folder: $e');
    }
  }

  static void _copyTree(Directory from, Directory to) {
    to.createSync(recursive: true);
    for (final e in from.listSync()) {
      final name = e.uri.pathSegments.where((x) => x.isNotEmpty).last;
      if (e is Directory) {
        _copyTree(e, Directory('${to.path}${Platform.pathSeparator}$name'));
      } else if (e is File) {
        e.copySync('${to.path}${Platform.pathSeparator}$name');
      }
    }
  }

  static Future<bool> _isOurServer(int pid) async {
    if (Platform.isWindows) return false;
    try {
      final r = await Process.run('ps', ['-o', 'command=', '-p', '$pid']);
      return '${r.stdout}'.contains('dashboard/server.ts');
    } catch (_) {
      return false;
    }
  }
}

String? launchEnv(String name) => Platform.environment[name];
