// Typed views over the dashboard server's JSON (shapes: backend/shared/types.ts).
// Each wraps the raw map so fields the server adds later are not lost.
import 'dart:convert';

typedef Json = Map<String, dynamic>;

int? _int(Object? v) => v is int
    ? v
    : v is num
    ? v.toInt()
    : v is String
    ? int.tryParse(v)
    : null;
double _num(Object? v) => v is num
    ? v.toDouble()
    : v is String
    ? double.tryParse(v) ?? 0
    : 0;
bool _bool(Object? v) => v == true || v == 1;
Json _obj(Object? v) {
  if (v is Map) return v.cast<String, dynamic>();
  if (v is String && v.isNotEmpty) {
    try {
      final d = jsonDecode(v);
      if (d is Map) return d.cast<String, dynamic>();
    } catch (_) {}
  }
  return {};
}

List<T> _list<T>(Object? v, T Function(Json) f) => v is List
    ? [
        for (final e in v)
          if (e is Map) f(e.cast<String, dynamic>()),
      ]
    : <T>[];

class Session {
  Session(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  String get name => (raw['name'] as String?)?.isNotEmpty == true ? raw['name'] as String : id;
  String get projectDir => raw['project_dir'] as String? ?? '';
  String get status => raw['status'] as String? ?? 'active';
  int get createdAt => _int(raw['created_at']) ?? 0;
  int get lastActiveAt => _int(raw['last_active_at']) ?? createdAt;
  Json get config => _obj(raw['config']);
}

class SlotSettings {
  SlotSettings(Json snap)
    : model = snap['model'] is String ? snap['model'] as String : '',
      effort = snap['effort'] is String ? snap['effort'] as String : '',
      approvalMode = (snap['approval_mode'] as String?)?.isNotEmpty == true ? snap['approval_mode'] as String : 'bypass',
      tokenLimit = _num(snap['token_limit']) > 0 ? _num(snap['token_limit']).round() : 0,
      limitHit = snap['limit_hit'] is String ? snap['limit_hit'] as String : '',
      providerId = snap['provider_id'] is String ? snap['provider_id'] as String : '',
      providerName = snap['provider_name'] is String ? snap['provider_name'] as String : '',
      cliId = snap['cli_id'] is String ? snap['cli_id'] as String : '',
      cliName = snap['cli_name'] is String ? snap['cli_name'] as String : '',
      lastSummary = snap['last_summary'] is String ? snap['last_summary'] as String : null;
  final String model, effort, approvalMode, limitHit, providerId, providerName, cliId, cliName;
  final int tokenLimit;
  final String? lastSummary;
}

class Workspace {
  Workspace(this.raw);
  final Json raw;
  String get path => raw['path'] as String? ?? '';
  String get branch => raw['branch'] as String? ?? '';
}

class Slot {
  Slot(this.raw) : settings = SlotSettings(_obj(raw['context_snapshot'])) {
    final w = _obj(raw['context_snapshot'])['workspace'];
    workspace = w is Map ? Workspace(w.cast()) : null;
  }
  final Json raw;
  final SlotSettings settings;

  /// The agent's own git worktree (isolated agents)
  late final Workspace? workspace;
  int get id => _int(raw['id']) ?? 0;
  String get sessionId => raw['session_id'] as String? ?? '';
  String get agentType => raw['agent_type'] as String? ?? 'claude';
  String? get displayName => raw['display_name'] as String?;
  String get name => displayName ?? 'Slot $id';
  String? get role => raw['role'] as String?;
  String? get roleDescription => raw['role_description'] as String?;
  String? get peerId => raw['peer_id'] as String?;
  String get status => raw['status'] as String? ?? 'disconnected';
  bool get online => status == 'connected';
  String get taskState => raw['task_state'] as String? ?? 'idle';
  bool get released => taskState == 'released';
  bool get paused => _bool(raw['paused']);
  int get inputTokens => _int(raw['input_tokens']) ?? 0;
  int get outputTokens => _int(raw['output_tokens']) ?? 0;
  int get cacheReadTokens => _int(raw['cache_read_tokens']) ?? 0;
  double get costUsd => _num(raw['cost_usd']);
  int get usedTokens => inputTokens + outputTokens;
  bool get isReviewer => RegExp('qa|review|test|lead', caseSensitive: false).hasMatch(role ?? '');
}

class Peer {
  Peer(this.raw);
  final Json raw;
  String get id => raw['id'] as String? ?? '';
  String get summary => raw['summary'] as String? ?? '';
}

class Message {
  Message(this.raw);
  final Json raw;
  int get id => _int(raw['id']) ?? 0;
  String get fromId => raw['from_id'] as String? ?? '';
  int? get fromSlotId => _int(raw['from_slot_id']);
  String get toId => raw['to_id'] as String? ?? '';
  int? get toSlotId => _int(raw['to_slot_id']);
  String get text => raw['text'] as String? ?? '';
  String get type => raw['msg_type'] as String? ?? 'chat';
  DateTime get sentAt => DateTime.tryParse(raw['sent_at'] as String? ?? '')?.toLocal() ?? DateTime.now();
  static const systemTypes = {'system', 'control', 'team_change', 'role_assignment', 'rename', 'release'};
  bool get isSystem => systemTypes.contains(type);
}

class Guardrail {
  Guardrail(this.raw);
  final Json raw;
  String get id => raw['id'] as String? ?? '';
  String get label => raw['label'] as String? ?? id;
  String get description => raw['description'] as String? ?? '';
  num get currentValue => raw['current_value'] as num? ?? 0;
  String get unit => raw['unit'] as String? ?? '';
  String get action => raw['action'] as String? ?? 'monitor';
  bool get adjustable => _bool(raw['adjustable']);
  bool get overridden => _bool(raw['is_overridden']);
  Json get usage => _obj(raw['usage']);
  String get usageStatus => usage['status'] as String? ?? 'ok';
}

class FileLock {
  FileLock(this.raw);
  final Json raw;
  int get id => _int(raw['id']) ?? 0;
  String get filePath => raw['file_path'] as String? ?? '';
  int get heldBySlot => _int(raw['held_by_slot']) ?? 0;
  int get acquiredAt => _int(raw['acquired_at']) ?? 0;
  int get expiresAt => _int(raw['expires_at']) ?? 0;
  String get purpose => raw['purpose'] as String? ?? '';
}

class Ownership {
  Ownership(this.raw);
  final Json raw;
  int get slotId => _int(raw['slot_id']) ?? 0;
  String get pattern => raw['path_pattern'] as String? ?? '';
  String get assignedBy => raw['assigned_by'] as String? ?? '';
  int get assignedAt => _int(raw['assigned_at']) ?? 0;
}

class PlanItem {
  PlanItem(this.raw);
  final Json raw;
  int get id => _int(raw['id']) ?? 0;
  String get label => raw['label'] as String? ?? '';
  String get status => raw['status'] as String? ?? 'pending';
  int? get assignedToSlot => _int(raw['assigned_to_slot']);
}

class Plan {
  Plan(this.raw)
    : items = _list(raw['items'], PlanItem.new),
      meta = raw['plan'] is Map ? (raw['plan'] as Map).cast<String, dynamic>() : null;
  final Json raw;
  final Json? meta;
  final List<PlanItem> items;
  String get title => meta?['title'] as String? ?? '';
  int get completion => _int(raw['completion']) ?? 0;
}

class Knowledge {
  Knowledge(this.raw);
  final Json raw;
  String get key => raw['key'] as String? ?? '';
  String get value => raw['value'] as String? ?? '';
  String get category => raw['category'] as String? ?? 'context';
  String? get by => raw['created_by_name'] as String?;
  int get updatedAt => _int(raw['updated_at']) ?? 0;
}

/// A cross-review (backend shared/reviews.ts): a deliverable reviewed by agents of other vendors.
class ReviewParty {
  ReviewParty(this.raw);
  final Json raw;
  int get slot => _int(raw['slot']) ?? 0;
  String get name => raw['name'] as String? ?? '';
  String get type => raw['type'] as String? ?? '';
}

class ReviewVerdict extends ReviewParty {
  ReviewVerdict(super.raw);
  String get verdict => raw['verdict'] as String? ?? '';
  String get points => raw['points'] as String? ?? '';
}

class Review {
  Review(this.raw);
  final Json raw;
  String get id => raw['id'] as String? ?? '';
  String get title => raw['title'] as String? ?? '';
  String get kind => raw['kind'] as String? ?? 'other';
  String get artifact => raw['artifact'] as String? ?? '';
  String? get notes => raw['notes'] as String?;
  String get status => raw['status'] as String? ?? 'pending';
  String? get dispute => raw['dispute'] as String?;
  int get round => _int(raw['round']) ?? 1;
  int get updatedAt => _int(raw['updated_at']) ?? 0;
  ReviewParty get author => ReviewParty(_obj(raw['requested_by']));
  List<ReviewParty> get reviewers => _list(raw['reviewers'], ReviewParty.new);
  List<ReviewParty> get waitingFor => _list(raw['waiting_for'], ReviewParty.new);
  List<ReviewVerdict> get verdicts => _list(raw['verdicts'], ReviewVerdict.new);
  Json? get reply => raw['reply'] is Map ? _obj(raw['reply']) : null;
  Json? get decision => raw['decision'] is Map ? _obj(raw['decision']) : null;
}

class Approval {
  Approval(this.raw);
  final Json raw;
  int get id => _int(raw['id']) ?? 0;
  int get slotId => _int(raw['slot_id']) ?? 0;
  String get tool => raw['tool'] as String? ?? '';
  String get title => raw['title'] as String? ?? '';
  Json get input => _obj(raw['input']);
  int get createdAt => _int(raw['created_at']) ?? 0;
}

class LiveActivity {
  LiveActivity(this.raw);
  final Json raw;
  bool get busy => _bool(raw['busy']);
  String get phase => raw['phase'] as String? ?? 'idle';
  String get text => raw['text'] as String? ?? '';
  String? get tool => raw['tool'] as String?;
  int? get since => _int(raw['since']);
}

class ActivityEntry {
  ActivityEntry(this.raw) : data = _obj(raw['data']);
  final Json raw;
  final Json data;
  int get id => _int(raw['id']) ?? 0;
  int get slotId => _int(raw['slot_id']) ?? 0;
  String get kind => raw['kind'] as String? ?? 'status';
  String get title => raw['title'] as String? ?? '';
  String? get detail => raw['detail'] as String?;
  int get ts => _int(raw['ts']) ?? 0;
}

/// The whole dashboard state, as pushed over the WebSocket (`{type: "state", data}`).
class DashboardState {
  DashboardState(this.raw)
    : session = raw['session'] is Map ? Session((raw['session'] as Map).cast()) : null,
      sessions = _list(raw['sessions'], Session.new),
      slots = _list(raw['slots'], Slot.new),
      peers = _list(raw['peers'], Peer.new),
      messages = _list(raw['messages'], Message.new),
      guardrails = _list(raw['guardrails'], Guardrail.new),
      fileLocks = _list(raw['fileLocks'], FileLock.new),
      fileOwnership = _list(raw['fileOwnership'], Ownership.new),
      plan = raw['plan'] is Map ? Plan((raw['plan'] as Map).cast()) : null,
      knowledge = _list(raw['knowledge'], Knowledge.new),
      reviews = _list(raw['reviews'], Review.new),
      approvals = _list(raw['approvals'], Approval.new),
      live = {
        for (final e in _obj(raw['live']).entries)
          if (e.value is Map) int.tryParse(e.key) ?? -1: LiveActivity((e.value as Map).cast()),
      },
      limits = {
        for (final e in _obj(raw['limits']).entries)
          if (e.value is num) e.key: e.value as num,
      },
      managedSlots = {
        for (final v in (raw['managedSlots'] as List? ?? const []))
          if (_int(v) case final i?) i,
      };

  final Json raw;
  final Session? session;
  final List<Session> sessions;
  final List<Slot> slots;
  final List<Peer> peers;
  final List<Message> messages;
  final List<Guardrail> guardrails;
  final List<FileLock> fileLocks;
  final List<Ownership> fileOwnership;
  final Plan? plan;
  final List<Knowledge> knowledge;
  final List<Review> reviews;
  final List<Approval> approvals;
  final Map<int, LiveActivity> live;
  final Map<String, num> limits;
  final Set<int> managedSlots;

  String? get sessionId => raw['sessionId'] as String?;
  bool get brokerAlive => _bool(raw['brokerAlive']);
  List<String> get brokerMissing => [for (final v in (raw['brokerMissing'] as List? ?? const [])) '$v'];
  String get brokerUrl => raw['brokerUrl'] as String? ?? '';
  bool get managed => _bool(raw['managed']);
  bool get humanGate => _bool(raw['humanGate']);

  /// Project confinement; on unless the server says otherwise (older servers send nothing)
  bool get confine => raw['confine'] != false;
  bool get qaMode => _bool(raw['qaMode']);
  bool get awaitingHuman => _bool(raw['awaitingHuman']);

  Slot? slotById(int? id) {
    if (id == null) return null;
    for (final s in slots) {
      if (s.id == id) return s;
    }
    return null;
  }

  List<Slot> get liveSlots => [
    for (final s in slots)
      if (!s.released) s,
  ];

  bool get sessionComplete =>
      slots.isNotEmpty &&
      slots.every((s) => s.status == 'disconnected') &&
      slots.every((s) => const {'approved', 'released', 'done_pending_review'}.contains(s.taskState));

  String? slotSummary(Slot slot) {
    if (slot.peerId != null) {
      for (final p in peers) {
        if (p.id == slot.peerId && p.summary.isNotEmpty) return p.summary;
      }
    }
    return slot.settings.lastSummary;
  }
}

class PlanWindow {
  PlanWindow(this.raw);
  final Json raw;
  String get label => raw['label'] as String? ?? '';
  double? get usedPercent => raw['usedPercent'] is num ? (raw['usedPercent'] as num).toDouble() : null;
  int? get resetsAt => _int(raw['resetsAt']);
  String? get detail => raw['detail'] as String?;
}

class PlanUsage {
  PlanUsage(this.raw) : windows = _list(raw['windows'], PlanWindow.new);
  final Json raw;
  final List<PlanWindow> windows;
  String get provider => raw['provider'] as String? ?? '';
  bool get ok => _bool(raw['ok']);
  String? get plan => raw['plan'] as String?;
  String? get note => (raw['note'] ?? raw['error']) as String?;
}

class ApiProvider {
  ApiProvider(this.raw);
  final Json raw;
  String get id => raw['id'] as String? ?? '';
  String get name => raw['name'] as String? ?? id;
  String get baseUrl => raw['base_url'] as String? ?? '';
  String get keyHint => raw['api_key_hint'] as String? ?? '';
  String get defaultModel => raw['default_model'] as String? ?? '';
  List<String> get models => [for (final m in (raw['models'] as List? ?? const [])) '$m'];
  /// The vendor's Anthropic-compatible endpoint: Claude Code agents can run on this provider
  String get anthropicBaseUrl => raw['anthropic_base_url'] as String? ?? '';
}

/// An agent CLI the team can run (agent type "custom", backend shared/cli-profiles.ts).
class CliProfile {
  CliProfile(this.raw);
  final Json raw;
  String get id => raw['id'] as String? ?? '';
  String get name => raw['name'] as String? ?? id;
  String get vendor => raw['vendor'] as String? ?? '';
  String get command => raw['command'] as String? ?? '';
  List<String> get args => [for (final a in (raw['args'] as List? ?? const [])) '$a'];
  List<String> get modelArgs => [for (final a in (raw['model_args'] as List? ?? const [])) '$a'];
  List<String> get models => [for (final m in (raw['models'] as List? ?? const [])) '$m'];
  List<String> get stateDirs => [for (final d in (raw['state_dirs'] as List? ?? const [])) '$d'];
  Map<String, String> get env => {for (final e in ((raw['env'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'};
  String get mcpKind => (raw['mcp'] as Map?)?['kind'] as String? ?? 'none';
  String get mcpPath => (raw['mcp'] as Map?)?['path'] as String? ?? '';
  String get output => raw['output'] as String? ?? 'text';
  String get install => raw['install'] as String? ?? '';
  String get docs => raw['docs'] as String? ?? '';
  bool get builtin => raw['builtin'] == true;
  bool get verified => raw['verified'] == true;
  bool get installed => raw['installed'] == true;
  String get path => raw['path'] as String? ?? '';
}

class FsEntry {
  FsEntry(this.raw);
  final Json raw;
  String get name => raw['name'] as String? ?? '';
  String get path => raw['path'] as String? ?? '';
  bool get isDir => raw['type'] == 'dir';
  int get size => _int(raw['size']) ?? 0;
}
