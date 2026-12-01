// System notifications for what needs the person while the window is in the
// background or closed: a step waiting for approval, the team waiting for the
// final sign-off, an agent messaging the person.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'i18n.dart';
import 'models.dart';

class Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _id = 0;

  /// Per session: what was already seen, so only new events notify
  String? _sid;
  final _seenApprovals = <int>{};
  final _seenMessages = <int>{};
  bool _wasAwaiting = false;

  Future<void> init() async {
    if (kIsWeb) return;
    try {
      _ready =
          await _plugin.initialize(
            settings: const InitializationSettings(
              macOS: DarwinInitializationSettings(),
              iOS: DarwinInitializationSettings(),
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
              linux: LinuxInitializationSettings(defaultActionName: 'Open'),
            ),
          ) ??
          false;
    } catch (_) {
      _ready = false; // a platform without notifications (Windows needs extra setup): stay silent
    }
  }

  bool get _inBackground => WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;

  Future<void> _show(String title, String body) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: _id++ % 1000,
        title: title,
        body: body.length > 220 ? '${body.substring(0, 220)}…' : body,
        notificationDetails: const NotificationDetails(
          macOS: DarwinNotificationDetails(presentSound: true),
          iOS: DarwinNotificationDetails(presentSound: true),
          android: AndroidNotificationDetails('synetheon', 'Synetheon', importance: Importance.high, priority: Priority.high),
        ),
      );
    } catch (_) {}
  }

  /// Compare a new state with what was seen; [enabled] is the person's setting.
  void observe(DashboardState s, {required bool enabled}) {
    final sid = s.sessionId;
    if (sid != _sid) {
      // A newly opened session: remember what is there, notify only what comes later
      _sid = sid;
      _seenApprovals
        ..clear()
        ..addAll(s.approvals.map((a) => a.id));
      _seenMessages
        ..clear()
        ..addAll(s.messages.map((m) => m.id));
      _wasAwaiting = s.awaitingHuman;
      return;
    }
    final notify = enabled && _inBackground;
    final session = s.session?.name ?? sid ?? '';

    for (final a in s.approvals) {
      if (_seenApprovals.add(a.id) && notify) {
        final who = s.slotById(a.slotId)?.name ?? '?';
        _show(tr('{name} is waiting for your approval', {'name': who}), '${tr(a.title)} · $session');
      }
    }
    for (final m in s.messages) {
      if (!_seenMessages.add(m.id) || !notify) continue;
      if (m.toId == 'human' && m.fromId != 'human' && !m.isSystem) {
        final who = s.slotById(m.fromSlotId)?.name ?? m.fromId;
        _show(tr('{name} → you', {'name': who}), m.text.replaceAll(RegExp(r'\s+'), ' '));
      }
    }
    if (s.awaitingHuman && !_wasAwaiting && notify) {
      _show(tr('Waiting for your approval'), tr('Every agent is approved. Review the work, then release it or send it back.'));
    }
    _wasAwaiting = s.awaitingHuman;
  }
}
