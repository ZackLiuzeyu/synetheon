// The local backend: the bun dashboard server (backend/dashboard/server.ts) that
// hosts the orchestrator. Desktop builds start and stop it; other platforms only
// connect to a server elsewhere.
import 'backend_stub.dart' if (dart.library.io) 'backend_io.dart' as impl;

enum BackendStatus { unsupported, stopped, starting, running, external, failed }

class BackendOptions {
  const BackendOptions({required this.port, this.lan = false, this.token = '', this.backendDir = ''});
  final int port;
  final bool lan;
  final String token;

  /// Overrides the bundled / sibling backend folder; empty = auto-detect.
  final String backendDir;
}

/// A launch setting from the environment (desktop only; null elsewhere).
String? launchEnv(String name) => impl.launchEnv(name);

abstract class LocalBackend {
  factory LocalBackend() = impl.LocalBackendImpl;

  bool get supported;
  BackendStatus get status;
  String? get error;
  String? get resolvedDir;
  List<String> get log;

  /// Notified on status and log changes.
  set onChange(void Function()? f);

  Future<void> start(BackendOptions options);
  Future<void> stop();
}
