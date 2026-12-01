import 'backend.dart';

class LocalBackendImpl implements LocalBackend {
  @override
  bool get supported => false;
  @override
  BackendStatus get status => BackendStatus.unsupported;
  @override
  String? get error => null;
  @override
  String? get resolvedDir => null;
  @override
  List<String> get log => const [];
  @override
  set onChange(void Function()? f) {}
  @override
  Future<void> start(BackendOptions options) async {}
  @override
  Future<void> stop() async {}
}

String? launchEnv(String name) => null;
