// ApiClient.post takes an action ("setup/status") and adds /api/ itself; a full path there becomes
// /api//api/… and fails with 404 (seen live in the setup guide).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('post() is called with actions, never with /api/ paths', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (RegExp(r"\.post\(\s*'/api/").hasMatch(lines[i])) offenders.add('${f.path}:${i + 1}');
      }
    }
    expect(offenders, isEmpty);
  });
}
