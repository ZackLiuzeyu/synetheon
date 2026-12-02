// In-app updates, the same flow as Medivia (pncs_app's AppUpdateService):
//   • a quiet check a few seconds after launch; "Later" hides the same version for 24 hours
//   • isForce or minSupportedVersion above this build make the dialog impossible to dismiss
//   • Settings → About has a manual "Check for updates"
//   • the dialog downloads the package for this platform from the site's latest.json, shows
//     byte progress, verifies SHA-256, then installs over this copy and relaunches it
//     (core/update_io.dart; macOS, Windows and Linux alike).
// version.json and latest.json are published with the website (public/product/synetheon/).
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'version.dart';
import 'update_stub.dart' if (dart.library.io) 'update_io.dart' as impl;

export 'update_stub.dart' if (dart.library.io) 'update_io.dart' show DownloadedUpdate, UpdateException, UpdateDownloader, updateDownloader, installUpdate, updatesSupported, updatePlatformKey;

/// The site's release channel, China first (punovia.cn), then punovia.com.
const updateOrigins = ['https://punovia.cn', 'https://punovia.com'];
const versionPath = '/product/synetheon/version.json';
const manifestPath = '/product/synetheon/releases/latest.json';

class AppVersionInfo {
  const AppVersionInfo({
    required this.latestVersion,
    this.latestBuild = 0,
    this.minSupportedVersion = '1.0.0',
    this.title = '',
    this.titleEn = '',
    this.releaseNotes = '',
    this.releaseNotesEn = '',
    this.isForce = false,
    this.publishDate,
  });

  final String latestVersion;
  final int latestBuild;

  /// Builds below this version must update (the dialog cannot be dismissed).
  final String minSupportedVersion;
  final String title, titleEn;

  /// One change per line.
  final String releaseNotes, releaseNotesEn;
  final bool isForce;
  final String? publishDate;

  /// version.json may override any field per platform: "platformOverrides": {"windows": {...}}.
  static Map<String, dynamic> withPlatformOverride(Map<String, dynamic> json, String? platform) {
    final o = json['platformOverrides'];
    if (platform == null || o is! Map || o[platform] is! Map) return json;
    return {...json, ...Map<String, dynamic>.from(o[platform] as Map)};
  }

  factory AppVersionInfo.fromJson(Map<String, dynamic> raw, {String? platform}) {
    final j = withPlatformOverride(raw, platform);
    return AppVersionInfo(
      latestVersion: j['latestVersion']?.toString() ?? '0.0.0',
      latestBuild: int.tryParse(j['latestBuild']?.toString() ?? '') ?? 0,
      minSupportedVersion: j['minSupportedVersion']?.toString() ?? '1.0.0',
      title: j['title']?.toString() ?? '',
      titleEn: j['titleEn']?.toString() ?? '',
      releaseNotes: j['releaseNotes']?.toString() ?? '',
      releaseNotesEn: j['releaseNotesEn']?.toString() ?? '',
      isForce: j['isForce'] == true,
      publishDate: j['publishDate']?.toString(),
    );
  }
}

int compareVersions(String a, String b) {
  List<int> parts(String v) =>
      (RegExp(r'\d+(?:\.\d+)*').stringMatch(v) ?? '0').split('.').map(int.parse).toList();
  final l = parts(a), r = parts(b);
  for (var i = 0; i < l.length || i < r.length; i++) {
    final c = (i < l.length ? l[i] : 0).compareTo(i < r.length ? r[i] : 0);
    if (c != 0) return c;
  }
  return 0;
}

/// A newer version, or the same version with a higher build.
bool isNewer(AppVersionInfo remote, {String current = appVersion, int build = appBuild}) {
  final c = compareVersions(remote.latestVersion, current);
  return c > 0 || (c == 0 && remote.latestBuild > build);
}

/// Must this build update? isForce, or this version is below minSupportedVersion.
bool mustUpdate(AppVersionInfo remote, {String current = appVersion}) =>
    remote.isForce || compareVersions(current, remote.minSupportedVersion) < 0;

class AppUpdateService {
  AppUpdateService(this.prefs, {http.Client? client}) : _client = client ?? http.Client();
  final SharedPreferences prefs;
  final http.Client _client;

  static const _dismissTime = 'app_update_dismiss_time';
  static const _dismissVersion = 'app_update_dismiss_version';
  static const _day = Duration(hours: 24);

  /// version.json from the first origin that answers; null when none does.
  Future<AppVersionInfo?> fetch() async {
    for (final origin in updateOrigins) {
      try {
        final res = await _client
            .get(Uri.parse('$origin$versionPath'), headers: {'Cache-Control': 'no-cache'})
            .timeout(const Duration(seconds: 6));
        if (res.statusCode != 200) continue;
        final j = jsonDecode(utf8.decode(res.bodyBytes));
        if (j is Map<String, dynamic>) return AppVersionInfo.fromJson(j, platform: impl.updatePlatformKey());
      } catch (e) {
        debugPrint('[update] $origin: $e');
      }
    }
    return null;
  }

  /// What the quiet launch check shows: null when up to date, or dismissed for this version within 24 h.
  Future<AppVersionInfo?> checkQuietly({DateTime? now}) async {
    if (!impl.updatesSupported) return null;
    final remote = await fetch();
    if (remote == null || !isNewer(remote)) return null;
    if (!mustUpdate(remote) && prefs.getString(_dismissVersion) == remote.latestVersion) {
      final at = DateTime.fromMillisecondsSinceEpoch(prefs.getInt(_dismissTime) ?? 0);
      if ((now ?? DateTime.now()).difference(at) < _day) return null;
    }
    return remote;
  }

  /// "Later": the same version stays quiet for 24 hours.
  Future<void> dismiss(AppVersionInfo remote, {DateTime? now}) async {
    await prefs.setInt(_dismissTime, (now ?? DateTime.now()).millisecondsSinceEpoch);
    await prefs.setString(_dismissVersion, remote.latestVersion);
  }
}
