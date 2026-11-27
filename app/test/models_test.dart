// The typed views over the server's JSON must survive what the server and older
// servers actually send: numbers as strings, JSON-encoded objects, 0/1 booleans,
// missing fields.
import 'package:flutter_test/flutter_test.dart';
import 'package:multiagents_app/core/models.dart';

void main() {
  group('Slot', () {
    test('reads numbers sent as strings and booleans sent as 0/1', () {
      final s = Slot({
        'id': '7',
        'agent_type': 'gemini',
        'status': 'connected',
        'paused': 1,
        'input_tokens': '1200',
        'output_tokens': 300.0,
        'cost_usd': '0.42',
      });
      expect(s.id, 7);
      expect(s.online, isTrue);
      expect(s.paused, isTrue);
      expect(s.usedTokens, 1500);
      expect(s.costUsd, closeTo(0.42, 1e-9));
    });

    test('defaults: unnamed, disconnected, idle claude', () {
      final s = Slot({'id': 3});
      expect(s.name, 'Slot 3');
      expect(s.agentType, 'claude');
      expect(s.online, isFalse);
      expect(s.taskState, 'idle');
      expect(s.released, isFalse);
      expect(s.paused, isFalse);
      expect(s.costUsd, 0);
    });

    test('released is a task state', () {
      expect(Slot({'id': 1, 'task_state': 'released'}).released, isTrue);
    });

    test('reviewer roles are recognised in any case', () {
      for (final r in ['Code Reviewer', 'QA Engineer', 'tech lead', 'Tester']) {
        expect(Slot({'id': 1, 'role': r}).isReviewer, isTrue, reason: r);
      }
      expect(Slot({'id': 1, 'role': 'Writer'}).isReviewer, isFalse);
      expect(Slot({'id': 1}).isReviewer, isFalse);
    });
  });

  group('Session', () {
    test('config may arrive as a JSON string or an object, or be broken', () {
      expect(Session({'id': 'a', 'config': '{"human_gate":true}'}).config['human_gate'], isTrue);
      expect(Session({'id': 'a', 'config': {'x': 1}}).config['x'], 1);
      expect(Session({'id': 'a', 'config': '{not json'}).config, isEmpty);
      expect(Session({'id': 'a'}).config, isEmpty);
    });

    test('name falls back to the id; last active falls back to created', () {
      final s = Session({'id': 'abc', 'name': '', 'created_at': 5});
      expect(s.name, 'abc');
      expect(s.lastActiveAt, 5);
      expect(s.status, 'active');
    });
  });

  group('DashboardState', () {
    Json slot(int id, String status, String task) => {'id': id, 'status': status, 'task_state': task};

    test('skips malformed list entries instead of throwing', () {
      final st = DashboardState({
        'slots': [slot(1, 'connected', 'working'), 'garbage', null, 42],
        'messages': 'not a list',
      });
      expect(st.slots.length, 1);
      expect(st.messages, isEmpty);
    });

    test('live activity is keyed by slot id; bad keys do not crash', () {
      final st = DashboardState({
        'live': {
          '2': {'busy': true, 'phase': 'tool', 'tool': 'Edit'},
          'x': {'busy': false},
          '3': 'nope',
        },
      });
      expect(st.live[2]!.busy, isTrue);
      expect(st.live[2]!.tool, 'Edit');
      expect(st.live.containsKey(3), isFalse);
    });

    test('managed slots accept numbers and numeric strings', () {
      final st = DashboardState({
        'managedSlots': [1, '2', 'x', 3.0],
      });
      expect(st.managedSlots, {1, 2, 3});
    });

    test('sandbox is on unless the server turns it off', () {
      expect(DashboardState({}).confine, isTrue);
      expect(DashboardState({'confine': false}).confine, isFalse);
    });

    test('a session is complete only when every agent is disconnected and finished', () {
      expect(DashboardState({'slots': []}).sessionComplete, isFalse);
      expect(
        DashboardState({
          'slots': [slot(1, 'disconnected', 'approved'), slot(2, 'disconnected', 'released')],
        }).sessionComplete,
        isTrue,
      );
      expect(
        DashboardState({
          'slots': [slot(1, 'disconnected', 'approved'), slot(2, 'connected', 'approved')],
        }).sessionComplete,
        isFalse,
      );
      expect(
        DashboardState({
          'slots': [slot(1, 'disconnected', 'working')],
        }).sessionComplete,
        isFalse,
      );
    });

    test('liveSlots drops released agents; slotById finds by id', () {
      final st = DashboardState({
        'slots': [slot(1, 'connected', 'working'), slot(2, 'disconnected', 'released')],
      });
      expect(st.liveSlots.map((s) => s.id), [1]);
      expect(st.slotById(2)!.released, isTrue);
      expect(st.slotById(9), isNull);
      expect(st.slotById(null), isNull);
    });

    test("an agent's summary comes from its peer, else from its saved settings", () {
      final st = DashboardState({
        'slots': [
          {'id': 1, 'peer_id': 'p1', 'context_snapshot': '{"last_summary":"from snapshot"}'},
          {'id': 2, 'peer_id': 'p2', 'context_snapshot': '{"last_summary":"saved"}'},
        ],
        'peers': [
          {'id': 'p1', 'summary': 'from peer'},
          {'id': 'p2', 'summary': ''},
        ],
      });
      expect(st.slotSummary(st.slots[0]), 'from peer');
      expect(st.slotSummary(st.slots[1]), 'saved');
    });
  });

  group('Review', () {
    test('parties, verdicts and the ruling are read from nested objects', () {
      final r = Review({
        'id': 'r1',
        'status': 'disputed',
        'round': '2',
        'requested_by': {'slot': 1, 'name': 'Writer', 'type': 'claude'},
        'reviewers': [
          {'slot': 2, 'name': 'Codex', 'type': 'codex'},
          {'slot': 3, 'name': 'Gemini', 'type': 'gemini'},
        ],
        'verdicts': [
          {'slot': 2, 'verdict': 'accept', 'points': 'ok'},
        ],
        'decision': {'verdict': 'revise'},
      });
      expect(r.round, 2);
      expect(r.author.type, 'claude');
      expect(r.reviewers.map((p) => p.type), ['codex', 'gemini']);
      expect(r.verdicts.single.verdict, 'accept');
      expect(r.decision!['verdict'], 'revise');
      expect(r.reply, isNull);
      expect(Review({}).kind, 'other');
    });
  });

  test('system messages are told apart from chat', () {
    expect(Message({'msg_type': 'release'}).isSystem, isTrue);
    expect(Message({'msg_type': 'chat'}).isSystem, isFalse);
    expect(Message({}).type, 'chat');
  });

  test('plan usage reads its windows and falls back to the error as a note', () {
    final u = PlanUsage({
      'provider': 'gemini',
      'ok': false,
      'error': 'not signed in',
      'windows': [
        {'label': 'Weekly', 'usedPercent': 40, 'resetsAt': '1700000000000'},
      ],
    });
    expect(u.ok, isFalse);
    expect(u.note, 'not signed in');
    expect(u.windows.single.usedPercent, 40.0);
    expect(u.windows.single.resetsAt, 1700000000000);
  });
}
