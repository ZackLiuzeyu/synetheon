// The web build has no local install to update.
class UpdateException implements Exception {
  const UpdateException(this.zh, this.en, {this.redownload = false});
  final String zh, en;
  final bool redownload;
  @override
  String toString() => en;
}

class DownloadedUpdate {
  const DownloadedUpdate(this.kind, this.version);
  final String kind;
  final String version;
}

const bool updatesSupported = false;
String? updatePlatformKey() => null;

class UpdateDownloader {
  void cancel() {}
  Future<DownloadedUpdate> download({
    required String requestedVersion,
    required void Function(int received, int total) onProgress,
    void Function()? onVerifying,
  }) async =>
      throw const UpdateException('浏览器中不能安装更新', 'Updates cannot be installed in a browser');
}

UpdateDownloader updateDownloader() => UpdateDownloader();

Future<void> installUpdate(DownloadedUpdate u, Future<void> Function() beforeQuit) async =>
    throw const UpdateException('浏览器中不能安装更新', 'Updates cannot be installed in a browser');
