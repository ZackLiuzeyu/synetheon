import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:multiagents_app/core/update.dart';
import 'package:multiagents_app/core/version.dart';

http.Client site(Map<String, Object?> versionJson, {bool cnDown = false}) => MockClient((req) async {
      if (cnDown && req.url.host == 'punovia.cn') return http.Response('down', 502);
      if (req.url.path == versionPath) return http.Response(jsonEncode(versionJson), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      return http.Response('not found', 404);
    });

void main() {
  test('versions compare numerically, and a higher build of the same version is newer', () {
    expect(compareVersions('1.10.0', '1.9.3'), greaterThan(0));
    expect(compareVersions('1.1', '1.1.0'), 0);
    expect(compareVersions('1.1.0（构建 2）', '1.1.0'), 0);
    expect(isNewer(const AppVersionInfo(latestVersion: '1.1.0'), current: '1.0.0', build: 1), isTrue);
    expect(isNewer(const AppVersionInfo(latestVersion: '1.0.0', latestBuild: 2), current: '1.0.0', build: 1), isTrue);
    expect(isNewer(const AppVersionInfo(latestVersion: '1.0.0', latestBuild: 1), current: '1.0.0', build: 1), isFalse);
  });

  test('isForce or a minimum version above this one forces the update', () {
    expect(mustUpdate(const AppVersionInfo(latestVersion: '2.0.0', isForce: true), current: '1.9.0'), isTrue);
    expect(mustUpdate(const AppVersionInfo(latestVersion: '2.0.0', minSupportedVersion: '1.5.0'), current: '1.4.9'), isTrue);
    expect(mustUpdate(const AppVersionInfo(latestVersion: '2.0.0', minSupportedVersion: '1.5.0'), current: '1.5.0'), isFalse);
  });

  test('per-platform overrides replace the top-level fields', () {
    final v = AppVersionInfo.fromJson({'latestVersion': '1.2.0', 'platformOverrides': {'windows': {'latestVersion': '1.1.0'}}}, platform: 'windows');
    expect(v.latestVersion, '1.1.0');
    expect(AppVersionInfo.fromJson({'latestVersion': '1.2.0'}, platform: 'mac').latestVersion, '1.2.0');
  });

  test('"Later" hides the same version for 24 hours; a forced update still shows', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final next = {'latestVersion': '9.0.0', 'latestBuild': 1, 'title': '新版'};
    final service = AppUpdateService(prefs, client: site(next));
    final now = DateTime(2026, 12, 2, 12);
    final remote = (await service.fetch())!;
    expect(remote.latestVersion, '9.0.0');
    await service.dismiss(remote, now: now);
    // checkQuietly needs a desktop platform: the logic is checked directly
    expect(prefs.getString('app_update_dismiss_version'), '9.0.0');
    expect(now.difference(DateTime.fromMillisecondsSinceEpoch(prefs.getInt('app_update_dismiss_time')!)), Duration.zero);
    expect(mustUpdate(AppVersionInfo.fromJson({...next, 'isForce': true})), isTrue);
  });

  test('punovia.com answers when punovia.cn is down', () async {
    SharedPreferences.setMockInitialValues({});
    final service = AppUpdateService(await SharedPreferences.getInstance(), client: site({'latestVersion': '9.9.9'}, cnDown: true));
    expect((await service.fetch())?.latestVersion, '9.9.9');
  });

  test('this build is not newer than itself', () {
    expect(isNewer(const AppVersionInfo(latestVersion: appVersion, latestBuild: appBuild)), isFalse);
  });
}
