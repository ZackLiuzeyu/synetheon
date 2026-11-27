// Terminal sessions: a shell on the server (backend/dashboard/terminal.ts) in the
// project folder or an agent's workspace, rendered by the xterm emulator. They
// live in the controller, so switching tabs keeps them running.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:xterm/xterm.dart';

import 'api.dart';
import 'i18n.dart';

class TermSession {
  TermSession({required this.title, required this.slotId}) {
    // Output arrives in chunks that may split a UTF-8 character; decode as a stream
    _text = _decoder.stream.transform(const Utf8Decoder(allowMalformed: true)).listen(terminal.write);
  }

  final String title;

  /// null = the project folder, else the agent whose workspace it runs in
  final int? slotId;
  final terminal = Terminal(maxLines: 10000);
  final controller = TerminalController();
  WebSocketChannel? _ch;
  StreamSubscription<dynamic>? _sub;
  bool exited = false;
  void Function()? onChange;

  final _decoder = StreamController<List<int>>();
  late final StreamSubscription<String> _text;

  void connect(ApiClient api, String sessionId) {
    final u = api.url('/ws/term', {
      'session_id': sessionId,
      if (slotId != null) 'slot_id': slotId,
      'cols': terminal.viewWidth,
      'rows': terminal.viewHeight,
    });
    final ch = WebSocketChannel.connect(u.replace(scheme: u.scheme == 'https' ? 'wss' : 'ws'));
    _ch = ch;
    terminal.onOutput = (data) => _send({'t': 'i', 'd': data});
    terminal.onResize = (w, h, _, _) => _send({'t': 'r', 'c': w, 'r': h});
    _sub = ch.stream.listen(
      (m) {
        if (m is String) {
          try {
            final j = jsonDecode(m);
            if (j is Map && j['t'] == 'exit') _ended(j['code'], j['error'] as String?);
          } catch (_) {
            terminal.write(m);
          }
        } else if (m is List<int>) {
          _decoder.add(m);
        } else if (m is ByteBuffer) {
          _decoder.add(m.asUint8List());
        }
      },
      onDone: () => _ended(null, null),
      onError: (Object e) => _ended(null, '$e'),
    );
    // The shell starts at the size the view has now; later changes go as resize messages
    ch.ready.then((_) => _send({'t': 'r', 'c': terminal.viewWidth, 'r': terminal.viewHeight})).catchError((Object e) => _ended(null, '$e'));
  }

  void _send(Map<String, Object?> m) {
    if (exited) return;
    try {
      _ch?.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  void _ended(Object? code, String? error) {
    if (exited) return;
    exited = true;
    final why = error != null ? ' · $error' : '';
    terminal.write('\r\n\x1b[2m[${tr('The shell ended')}${code != null ? ' ($code)' : ''}$why]\x1b[0m\r\n');
    onChange?.call();
  }

  void close() {
    exited = true;
    _sub?.cancel();
    _text.cancel();
    _decoder.close();
    try {
      _ch?.sink.close();
    } catch (_) {}
  }
}
