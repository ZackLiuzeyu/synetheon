// App state: connection settings, the local backend, the pushed dashboard state and
// the polls that the web dashboard runs (live typing, activity, plan limits).
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import '../ui/style.dart';
import 'backend.dart';
import 'push.dart';
import 'i18n.dart';
import 'models.dart';
import 'notify.dart';
import 'terminals.dart';

enum ConnMode { local, remote }

enum WsStatus { connecting, live, reconnecting }

const kTabs = ['chat', 'activity', 'changes', 'terminal', 'agents', 'plan', 'reviews', 'knowledge', 'files', 'stats'];

/// The built-in terminal needs a POSIX pseudo-terminal: not on a Windows backend (yet)
bool get terminalAvailable => kIsWeb || defaultTargetPlatform != TargetPlatform.windows;

/// The tabs this platform shows
List<String> get visibleTabs => [for (final t in kTabs) if (t != 'terminal' || terminalAvailable) t];

class AppController extends ChangeNotifier {
  AppController(this.prefs) {
    backend.onChange = notifyListeners;
    _load();
  }

  final SharedPreferences prefs;
  final LocalBackend backend = LocalBackend();
  final messengerKey = GlobalKey<ScaffoldMessengerState>();
  final notifier = Notifier();
  bool notificationsOn = true;

  /// The top bar shows the plan usage of every logged-in CLI (Settings can hide it)
  bool planMeterOn = true;

  final push = PushClient();

  /// Settings asked to replay the tutorial: the shell plays it on its next build
  bool tourRequested = false;

  // --- Settings (persisted) ---
  ConnMode mode = ConnMode.local;
  String remoteUrl = 'http://127.0.0.1:7900';
  String token = '';
  int port = 7900;
  bool lan = false;
  String backendDir = '';
  ThemeMode themeMode = ThemeMode.system;

  void _load() {
    mode = prefs.getString('mode') == 'remote' || !backend.supported ? ConnMode.remote : ConnMode.local;
    remoteUrl = prefs.getString('remoteUrl') ?? remoteUrl;
    token = prefs.getString('token') ?? '';
    port = prefs.getInt('port') ?? 7900;
    lan = prefs.getBool('lan') ?? false;
    backendDir = prefs.getString('backendDir') ?? '';
    themeMode = ThemeMode.values.byName(prefs.getString('theme') ?? 'system');
    // In a browser (the web view served by the backend, on its own or through a share link):
    // talk to the server that served the page, with the token from the link
    if (kIsWeb) {
      final here = Uri.base;
      remoteUrl = here.replace(path: '', query: '', fragment: '').toString().replaceAll(RegExp(r'[?#]+$'), '');
      final t = here.queryParameters['token'];
      if (t != null && t.isNotEmpty) token = t;
    }
    final lang = prefs.getString('lang');
    I18n.lang = lang ?? (WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'zh' ? 'zh' : 'en');
    showSystem = prefs.getBool('showSystem') ?? false;
    notificationsOn = prefs.getBool('notifications') ?? true;
    planMeterOn = prefs.getBool('planMeter') ?? true;
    AppFonts.use(prefs.getString('font'));
    AppFonts.useLatin(prefs.getString('fontLatin'));
    liveExpanded = prefs.getBool('liveExpanded') ?? true;
  }

  Future<void> saveSettings({
    required ConnMode mode,
    required String remoteUrl,
    required String token,
    required int port,
    required bool lan,
    required String backendDir,
  }) async {
    final restartLocal =
        mode == ConnMode.local &&
        (this.mode != mode || this.port != port || this.lan != lan || this.token != token || this.backendDir != backendDir);
    this
      ..mode = mode
      ..remoteUrl = remoteUrl
      ..token = token
      ..port = port
      ..lan = lan
      ..backendDir = backendDir;
    await prefs.setString('mode', mode.name);
    await prefs.setString('remoteUrl', remoteUrl);
    await prefs.setString('token', token);
    await prefs.setInt('port', port);
    await prefs.setBool('lan', lan);
    await prefs.setString('backendDir', backendDir);
    if (restartLocal && backend.status == BackendStatus.running) await backend.stop();
    await connect();
  }

  void setTheme(ThemeMode m) {
    themeMode = m;
    prefs.setString('theme', m.name);
    notifyListeners();
  }

  void setNotifications(bool on) {
    notificationsOn = on;
    prefs.setBool('notifications', on);
    notifyListeners();
  }

  void setFont(String id) {
    AppFonts.use(id);
    prefs.setString('font', id);
    notifyListeners();
  }

  void setLatinFont(String id) {
    AppFonts.useLatin(id);
    prefs.setString('fontLatin', id);
    notifyListeners();
  }

  void setPlanMeter(bool on) {
    planMeterOn = on;
    prefs.setBool('planMeter', on);
    if (on) loadPlanUsage();
    notifyListeners();
  }

  void setLang(String l) {
    I18n.lang = l;
    prefs.setString('lang', l);
    notifyListeners();
  }

  // --- Connection ---
  ApiClient? api;
  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _wsSub;
  WsStatus wsStatus = WsStatus.connecting;
  int _wsAttempt = 0;
  Timer? _reconnect, _keepalive, _livePoll, _activityPoll, _clock, _gitPoll, _planPoll;
  bool connectFailed = false;

  String get serverUrl => mode == ConnMode.local ? 'http://127.0.0.1:$port' : remoteUrl;

  Future<void> connect() async {
    _closeSocket();
    connectFailed = false;
    state = null;
    notifyListeners();
    if (mode == ConnMode.local && backend.supported) {
      await backend.start(BackendOptions(port: port, lan: lan, token: token, backendDir: backendDir));
      if (backend.status == BackendStatus.failed) {
        connectFailed = true;
        notifyListeners();
        return;
      }
    }
    api?.close();
    api = ApiClient(serverUrl, token: token);
    // This device gets alerts through Apple push once the backend has an APNs key
    push.start(api!);
    _openSocket();
    _startPolls();
  }

  void _openSocket() {
    final a = api;
    if (a == null) return;
    wsStatus = _wsAttempt == 0 ? WsStatus.connecting : WsStatus.reconnecting;
    notifyListeners();
    try {
      final ch = a.openSocket();
      _ws = ch;
      ch.ready
          .then((_) {
            _wsAttempt = 0;
            wsStatus = WsStatus.live;
            connectFailed = false;
            notifyListeners();
          })
          .catchError((_) {});
      _wsSub = ch.stream.listen(_onWs, onDone: _scheduleReconnect, onError: (_) => _scheduleReconnect());
    } catch (_) {
      _scheduleReconnect();
    }
    _keepalive ??= Timer.periodic(const Duration(seconds: 30), (_) {
      try {
        _ws?.sink.add('ping');
      } catch (_) {}
    });
  }

  void _scheduleReconnect() {
    _wsSub?.cancel();
    _wsSub = null;
    _ws = null;
    wsStatus = WsStatus.reconnecting;
    if (_wsAttempt >= 3 && state == null) connectFailed = true;
    notifyListeners();
    _reconnect?.cancel();
    final delay = min(500 * pow(2, _wsAttempt) + Random().nextInt(1000), 30000).toInt();
    _wsAttempt++;
    _reconnect = Timer(Duration(milliseconds: delay), _openSocket);
  }

  void _closeSocket() {
    _reconnect?.cancel();
    _wsSub?.cancel();
    _wsSub = null;
    try {
      _ws?.sink.close();
    } catch (_) {}
    _ws = null;
    _wsAttempt = 0;
  }

  // --- Dashboard state ---
  DashboardState? state;

  void _onWs(dynamic raw) {
    if (raw is! String || raw == 'pong') return;
    try {
      final msg = jsonDecode(raw);
      if (msg is Map && msg['type'] == 'state' && msg['data'] is Map) {
        final prev = state?.sessionId;
        state = DashboardState((msg['data'] as Map).cast());
        if (prev != state!.sessionId) _onSessionChanged();
        _applyLaunchView();
        notifier.observe(state!, enabled: notificationsOn);
        notifyListeners();
      }
    } catch (_) {}
  }

  void _onSessionChanged() {
    activity.reset();
    liveData = {};
    previewPath = null;
    previewDiff = null;
    explorerVersion++;
    git = null;
    gitError = null;
    gitDiffs.clear();
    changesSlot = null;
    branches = null;
    pr = null;
    // A terminal belongs to its session's folder
    _closeAllTerminals();
    composerTo = 'all';
  }

  String? get sid => state?.session != null ? state!.sessionId : null;

  /// The session the user is looking at, or a warning when there is none.
  String? requireSid() {
    final s = sid;
    if (s == null) toast(tr('No session selected — pick one on the left or start a New Team'), ToastKind.warn);
    return s;
  }

  bool _launchViewApplied = false;

  /// For product screenshots and demos: SYNETHEON_TAB opens a tab and SYNETHEON_PREVIEW a file
  /// in the preview, once the first session is shown. Unset in normal use.
  void _applyLaunchView() {
    if (_launchViewApplied || state?.session == null) return;
    _launchViewApplied = true;
    final tab = launchEnv('SYNETHEON_TAB');
    if (tab != null && kTabs.contains(tab)) activeTab = tab;
    final preview = launchEnv('SYNETHEON_PREVIEW');
    // After the session switch has settled (switching clears the preview)
    if (preview != null && preview.isNotEmpty) {
      Future.delayed(const Duration(seconds: 3), () {
        previewPath = preview;
        notifyListeners();
      });
    }
  }

  Future<void> selectSession(String id) async {
    try {
      await api?.post('session', {'session_id': id});
    } catch (e) {
      toast('$e', ToastKind.error);
    }
  }

  // --- UI state shared between panes ---
  String activeTab = 'chat';
  String composerTo = 'all';
  bool showSystem = false;
  int? chatFilter;
  int? activityFilter;
  bool liveExpanded = true;
  String? previewPath;
  int? previewLine;
  int explorerVersion = 0;
  final FocusNode composerFocus = FocusNode();
  final Map<String, String> drafts = {};

  /// Repaint after a UI-only change made from outside the controller.
  void refresh() => notifyListeners();

  void setTab(String t) {
    activeTab = t;
    notifyListeners();
    _pollActivity();
    if (t == 'stats') loadPlanUsage();
    if (t == 'changes') {
      loadGit();
      loadPr();
    }
  }

  void messageSlot(Slot slot) {
    activeTab = 'chat';
    composerTo = '${slot.id}';
    notifyListeners();
    composerFocus.requestFocus();
  }

  /// Text the composer appends on its next build (a file mentioned from the preview).
  String? pendingInsert;
  void mention(String path) {
    pendingInsert = path;
    activeTab = 'chat';
    notifyListeners();
    composerFocus.requestFocus();
  }

  void showActivity(Slot slot) {
    activityFilter = slot.id;
    setTab('activity');
  }

  void openPreview(String path, [int? line]) {
    previewPath = path;
    previewLine = line;
    previewDiff = null;
    notifyListeners();
  }

  /// A changed file (Changes tab) whose diff the right-hand preview pane shows.
  Json? previewDiff;

  void openDiff(Json file) {
    previewDiff = file;
    previewPath = null;
    notifyListeners();
  }

  void closeDiff() {
    previewDiff = null;
    notifyListeners();
  }

  void setShowSystem(bool v) {
    showSystem = v;
    prefs.setBool('showSystem', v);
    notifyListeners();
  }

  void toggleLiveExpanded() {
    liveExpanded = !liveExpanded;
    prefs.setBool('liveExpanded', liveExpanded);
    notifyListeners();
  }

  String? draft(String key) => drafts[key] ?? prefs.getString('draft:$key');
  void saveDraft(String key, String value) {
    drafts[key] = value;
    if (value.isEmpty) {
      prefs.remove('draft:$key');
    } else {
      prefs.setString('draft:$key', value);
    }
  }

  // --- Polls ---
  Map<int, LiveActivity> liveData = {};
  String? _liveSid;
  bool _livePolling = false;
  DateTime _liveAt = DateTime(0);
  final activity = ActivityLog();
  bool _activityPolling = false;

  void _startPolls() {
    _livePoll?.cancel();
    _activityPoll?.cancel();
    _clock?.cancel();
    _planPoll?.cancel();
    _gitPoll?.cancel();
    _gitPoll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (activeTab == 'changes' || DateTime.now().difference(_gitAt).inSeconds >= 20) loadGit();
    });
    _livePoll = Timer.periodic(const Duration(milliseconds: 800), (_) => _pollLive());
    _activityPoll = Timer.periodic(const Duration(milliseconds: 1500), (_) => _pollActivity());
    // Durations ("2m 10s", "in 4m") tick even without a state push
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (liveData.values.any((l) => l.busy) || (state?.fileLocks.isNotEmpty ?? false)) notifyListeners();
    });
    // Logged-in CLIs are found by reading their plans; the meter follows them every few minutes
    loadPlanUsage();
    _planPoll?.cancel();
    _planPoll = Timer.periodic(const Duration(minutes: 5), (_) {
      if (planMeterOn) loadPlanUsage();
    });
  }

  Future<void> _pollLive() async {
    final s = sid;
    if (_livePolling || s == null || activeTab != 'chat' || api == null) return;
    final anyBusy = liveData.values.any((l) => l.busy);
    if (!anyBusy && DateTime.now().difference(_liveAt).inMilliseconds < 3000) return;
    _livePolling = true;
    try {
      final data = await api!.get('/api/live', {'session_id': s});
      if (s == sid && data is Map) {
        liveData = {
          for (final e in data.entries)
            if (e.value is Map) int.tryParse('${e.key}') ?? -1: LiveActivity((e.value as Map).cast()),
        };
        _liveSid = s;
        _liveAt = DateTime.now();
        notifyListeners();
      }
    } catch (_) {
      // next tick
    } finally {
      _livePolling = false;
    }
  }

  Map<int, LiveActivity> get live => _liveSid == sid ? liveData : const {};

  Future<void> _pollActivity() async {
    final s = sid;
    if (_activityPolling || s == null || activeTab != 'activity' || api == null) return;
    if (activity.sid != s) {
      activity.reset();
      activity.sid = s;
    }
    _activityPolling = true;
    try {
      final data = await api!.get('/api/activity', {
        'session_id': s,
        'limit': activity.lastId > 0 ? 1000 : 600,
        if (activity.lastId > 0) 'after_id': activity.lastId,
      });
      if (s != sid || data is! List || data.isEmpty) return;
      activity.add([
        for (final e in data)
          if (e is Map) ActivityEntry(e.cast()),
      ]);
      notifyListeners();
    } catch (_) {
      // retried next tick
    } finally {
      _activityPolling = false;
    }
  }

  // --- Terminals (Terminal tab) ---
  final terminals = <TermSession>[];
  int activeTerminal = 0;

  /// Open a shell in the project folder, or with [slotId] in that agent's workspace.
  void openTerminal({int? slotId}) {
    final s = sid;
    if (s == null || api == null) return;
    final slot = state?.slotById(slotId);
    final t = TermSession(title: slot == null ? tr('Project folder') : slot.name, slotId: slotId)..onChange = notifyListeners;
    t.connect(api!, s);
    terminals.add(t);
    activeTerminal = terminals.length - 1;
    setTab('terminal');
  }

  void closeTerminal(int i) {
    if (i < 0 || i >= terminals.length) return;
    terminals.removeAt(i).close();
    activeTerminal = activeTerminal.clamp(0, terminals.isEmpty ? 0 : terminals.length - 1);
    notifyListeners();
  }

  void _closeAllTerminals() {
    for (final t in terminals) {
      t.close();
    }
    terminals.clear();
    activeTerminal = 0;
  }

  // --- Git changes of the project (Changes tab) ---
  Json? git;
  String? gitError;

  /// The checkout the Changes tab shows: null = the main folder, else an agent's workspace
  int? changesSlot;

  void showChanges(int? slotId) {
    changesSlot = slotId;
    git = null;
    branches = null;
    pr = null;
    gitDiffs.clear();
    unawaited(loadPr());
    setTab('changes');
  }

  Map<String, Object?> get gitScope => {'session_id': sid, if (changesSlot != null) 'slot_id': changesSlot};
  bool _gitLoading = false;
  DateTime _gitAt = DateTime(0);
  final gitDiffs = <String, Json>{};

  /// Branches / remote of the shown checkout, and the open PR of its branch (gh)
  Json? branches;
  Json? pr;
  bool prLoading = false;

  Future<void> loadBranches() async {
    final s = sid;
    if (s == null || api == null) return;
    final scope = changesSlot;
    try {
      final r = await api!.get('/api/git/branches', gitScope);
      if (s != sid || scope != changesSlot) return;
      branches = (r as Map).cast();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> loadPr() async {
    final s = sid;
    if (s == null || api == null || prLoading) return;
    final scope = changesSlot;
    prLoading = true;
    try {
      final r = await api!.get('/api/git/pr', gitScope);
      if (s != sid || scope != changesSlot) return;
      pr = ((r as Map)['pr'] as Map?)?.cast();
    } catch (_) {
      pr = null;
    } finally {
      prLoading = false;
      notifyListeners();
    }
  }

  int get changesCount => git?['repo'] == true ? ((git!['files'] as List?)?.length ?? 0) : 0;

  Future<void> loadGit() async {
    final s = sid;
    if (s == null || api == null || _gitLoading) return;
    _gitLoading = true;
    _gitAt = DateTime.now();
    try {
      final scope = changesSlot;
      final r = await api!.get('/api/git/status', gitScope);
      if (scope != changesSlot) return;
      if (s != sid) return;
      final changed = jsonEncode(r) != jsonEncode(git);
      git = (r as Map).cast();
      gitError = null;
      if (activeTab == 'changes') unawaited(loadBranches());
      if (changed) {
        gitDiffs.clear();
        notifyListeners();
      }
    } catch (e) {
      if (s == sid && gitError != '$e') {
        gitError = '$e';
        notifyListeners();
      }
    } finally {
      _gitLoading = false;
    }
  }

  Future<Json?> gitDiff(String path) async {
    final hit = gitDiffs[path];
    if (hit != null) return hit;
    final s = sid;
    if (s == null || api == null) return null;
    final r = ((await api!.get('/api/git/diff', {...gitScope, 'path': path})) as Map).cast<String, dynamic>();
    if (s == sid) gitDiffs[path] = r;
    return r;
  }

  List<PlanUsage>? planUsage;
  String? planUsageError;
  bool planUsageLoading = false;
  DateTime _planAt = DateTime(0);

  Future<void> loadPlanUsage({bool refresh = false}) async {
    if (planUsageLoading || api == null) return;
    if (!refresh && planUsage != null && DateTime.now().difference(_planAt).inSeconds < 120) return;
    planUsageLoading = true;
    notifyListeners();
    try {
      final r = await api!.get('/api/plan-usage', {if (refresh) 'refresh': 1});
      planUsage = [for (final p in (r as List)) PlanUsage((p as Map).cast())];
      planUsageError = null;
      _planAt = DateTime.now();
    } catch (e) {
      planUsageError = '$e';
    } finally {
      planUsageLoading = false;
      notifyListeners();
    }
  }

  Map<String, bool>? _availability;
  Future<Map<String, bool>> availability({bool fresh = false}) async {
    if (_availability != null && !fresh) return _availability!;
    try {
      final r = await api!.post('agents/available');
      _availability = (r as Map).map((k, v) => MapEntry('$k', v == true));
    } catch (_) {
      _availability = {};
    }
    return _availability!;
  }

  void invalidateAvailability() => _availability = null;

  List<ApiProvider> providers = [];
  Future<List<ApiProvider>> loadProviders() async {
    try {
      final r = await api!.post('providers/list');
      providers = [for (final p in (r as List)) ApiProvider((p as Map).cast())];
    } catch (_) {
      providers = [];
    }
    notifyListeners();
    return providers;
  }

  ApiProvider? providerById(String id) {
    for (final p in providers) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Providers Claude Code can run on (they have an Anthropic-compatible URL)
  List<ApiProvider> get claudeProviders => [for (final p in providers) if (p.anthropicBaseUrl.isNotEmpty) p];

  // --- Agent CLIs (agent type "custom") ---
  List<CliProfile> clis = [];
  Future<List<CliProfile>> loadClis() async {
    try {
      final r = await api!.post('clis/list');
      clis = [for (final p in (r as List)) CliProfile((p as Map).cast())];
    } catch (_) {
      clis = [];
    }
    notifyListeners();
    return clis;
  }

  CliProfile? cliById(String id) {
    for (final p in clis) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// The first installed CLI, for a new custom agent
  String get defaultCli => clis.firstWhere((c) => c.installed, orElse: () => clis.isNotEmpty ? clis.first : CliProfile(const {})).id;

  // --- Actions ---

  /// Run an action and report the server's answer, never a guessed success.
  Future<dynamic> run(String label, Future<dynamic> Function() fn) async {
    try {
      final result = await fn();
      final msg = result is Map ? result['message'] as String? : null;
      final warn = result is Map && result['warning'] != null;
      toast(msg != null ? tr(msg) : tr('{label}: done', {'label': tr(label)}), warn ? ToastKind.warn : ToastKind.ok);
      return result ?? true;
    } catch (e) {
      toast(tr('{label} failed: {error}', {'label': tr(label), 'error': tr('$e')}), ToastKind.error);
      return null;
    }
  }

  Future<dynamic> post(String action, Json body) => api!.post(action, body);

  void toast(String text, [ToastKind kind = ToastKind.info, String? actionLabel, VoidCallback? onAction]) {
    final m = messengerKey.currentState;
    if (m == null) return;
    final ctx = messengerKey.currentContext;
    final scheme = ctx != null ? Theme.of(ctx).colorScheme : null;
    final color = switch (kind) {
      ToastKind.ok => const Color(0xFF3E7B5C),
      ToastKind.warn => const Color(0xFFA9782B),
      ToastKind.error => scheme?.error ?? Colors.red,
      ToastKind.info => const Color(0xFF1C2230),
    };
    m.showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        width: 460,
        duration: Duration(milliseconds: kind == ToastKind.error ? 9000 : 4500),
        action: actionLabel != null && onAction != null ? SnackBarAction(label: actionLabel, textColor: const Color(0xFFE8D3A2), onPressed: onAction) : null,
      ),
    );
  }

  Future<void> shutdown() async {
    _closeSocket();
    _keepalive?.cancel();
    _livePoll?.cancel();
    _activityPoll?.cancel();
    _clock?.cancel();
    _planPoll?.cancel();
    _gitPoll?.cancel();
    _closeAllTerminals();
    if (backend.status == BackendStatus.running) await backend.stop();
  }
}

enum ToastKind { info, ok, warn, error }

/// The activity timeline, fetched incrementally with `after_id`.
class ActivityLog {
  String? sid;
  List<ActivityEntry> entries = [];
  int lastId = 0;
  int version = 0;

  void reset() {
    sid = null;
    entries = [];
    lastId = 0;
    version++;
  }

  void add(List<ActivityEntry> fresh) {
    entries.addAll(fresh);
    lastId = fresh.last.id;
    if (entries.length > 3000) entries = entries.sublist(entries.length - 2500);
    version++;
  }
}
