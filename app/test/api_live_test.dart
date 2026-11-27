// Read-only checks of the client against a running dashboard server:
//   MA_SERVER=http://127.0.0.1:7900 [MA_TOKEN=…] flutter test test/api_live_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:multiagents_app/core/api.dart';
import 'package:multiagents_app/core/models.dart';
import 'package:multiagents_app/core/terminals.dart';

void main() {
  final server = Platform.environment['MA_SERVER'];
  final skip = server == null ? 'set MA_SERVER to run' : null;
  late ApiClient api;

  setUp(() => api = ApiClient(server ?? 'http://127.0.0.1:1', token: Platform.environment['MA_TOKEN'] ?? ''));
  tearDown(() => api.close());

  test('ping and broker status', () async {
    expect(await api.ping(), isTrue);
    final b = await api.get('/api/broker') as Map;
    expect(b['alive'], isTrue);
  }, skip: skip);

  test('websocket pushes a full state that parses', () async {
    final ch = api.openSocket();
    final msg = await ch.stream.firstWhere((m) => m is String && m.startsWith('{')).timeout(const Duration(seconds: 10));
    await ch.sink.close();
    final data = jsonDecode(msg as String) as Map;
    expect(data['type'], 'state');
    final s = DashboardState((data['data'] as Map).cast());
    expect(s.brokerAlive, isTrue);
    expect(s.sessions, isNotEmpty);
    for (final slot in s.slots) {
      expect(slot.name, isNotEmpty);
    }
  }, skip: skip);

  test('control action answers, and errors carry the server message', () async {
    final avail = await api.post('agents/available') as Map;
    expect(avail.keys, containsAll(['claude', 'codex', 'gemini', 'api']));
    await expectLater(
      api.post('session/control', {'session_id': '__no_such_session__', 'action': 'pause'}),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 404).having((e) => e.message, 'message', contains('not found'))),
    );
  }, skip: skip);

  test('file listing of the current session', () async {
    final ch = api.openSocket();
    final msg = await ch.stream.firstWhere((m) => m is String && m.startsWith('{')).timeout(const Duration(seconds: 10));
    await ch.sink.close();
    final sid = (jsonDecode(msg as String)['data'] as Map)['sessionId'] as String?;
    if (sid == null) return;
    final r = await api.get('/api/fs/list', {'session_id': sid, 'path': ''}) as Map;
    expect(r['entries'], isA<List>());
    await expectLater(api.get('/api/fs/list', {'session_id': sid, 'path': '../../..'}), throwsA(isA<ApiException>()));
  }, skip: skip);

  test('a terminal: keystrokes reach the shell and its output (with Chinese) lands in the buffer', () async {
    final sid = Platform.environment['MA_SESSION'];
    if (sid == null) return;
    final t = TermSession(title: 't', slotId: null)..connect(api, sid);
    await Future<void>.delayed(const Duration(seconds: 2));
    t.terminal.textInput('echo 终端_\$((6*7))\r');
    final until = DateTime.now().add(const Duration(seconds: 12));
    while (!t.terminal.buffer.getText().contains('终端_42') && DateTime.now().isBefore(until)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(t.terminal.buffer.getText(), contains('终端_42'));
    t.close();
  }, skip: skip);

  test('unreachable server maps to a friendly error', () async {
    final dead = ApiClient('http://127.0.0.1:1');
    await expectLater(dead.post('agents/available'), throwsA(isA<ApiException>().having((e) => e.message, 'm', 'Dashboard server unreachable')));
    expect(await dead.ping(), isFalse);
    dead.close();
  });

  test('token rides as Bearer header and as query on file URLs', () {
    final a = ApiClient('http://h:7900/', token: 'abc');
    expect(a.fsUrl('raw', 's', {'path': 'a b.md'}).toString(), 'http://h:7900/api/fs/raw?session_id=s&path=a+b.md&token=abc');
    expect(a.url('/ws').toString(), 'http://h:7900/ws?token=abc');
    a.close();
  });
}
