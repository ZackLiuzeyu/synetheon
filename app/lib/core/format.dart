import 'i18n.dart';

String fmtTokens(num n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}

String fmtUsd(num n) => '\$${n < 1 ? n.toStringAsFixed(3) : n.toStringAsFixed(2)}';

String fmtBytes(num n) {
  if (n >= 1 << 30) return '${(n / (1 << 30)).toStringAsFixed(1)} GB';
  if (n >= 1 << 20) return '${(n / (1 << 20)).toStringAsFixed(1)} MB';
  if (n >= 1 << 10) return '${(n / (1 << 10)).toStringAsFixed(1)} KB';
  return '$n B';
}

String fmtDuration(num ms) {
  final t = (ms / 1000).round().clamp(0, 1 << 40);
  final d = t ~/ 86400, h = (t % 86400) ~/ 3600, m = (t % 3600) ~/ 60, s = t % 60;
  if (d >= 2) return tr('{d}d {h}h', {'d': d, 'h': h});
  if (d > 0 || h > 0) return tr('{h}h {m}m', {'h': d * 24 + h, 'm': m});
  return m > 0 ? tr('{m}m {s}s', {'m': m, 's': s}) : tr('{s}s', {'s': s});
}

String two(int n) => n.toString().padLeft(2, '0');

String fmtTime(DateTime t) => '${two(t.hour)}:${two(t.minute)}';
String fmtTimeMs(int ms) => fmtTime(DateTime.fromMillisecondsSinceEpoch(ms));

String fmtDay(DateTime d) {
  final now = DateTime.now();
  bool same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  if (same(d, now)) return tr('Today');
  if (same(d, now.subtract(const Duration(days: 1)))) return tr('Yesterday');
  return I18n.lang == 'zh' ? '${d.year}年${d.month}月${d.day}日' : '${d.year}-${two(d.month)}-${two(d.day)}';
}

String timeSince(int epoch) {
  if (epoch == 0) return '';
  final s = ((DateTime.now().millisecondsSinceEpoch - epoch) / 1000).round();
  if (s < 60) return tr('{n}s ago', {'n': s});
  final m = s ~/ 60;
  if (m < 60) return tr('{n}m ago', {'n': m});
  final h = m ~/ 60;
  if (h < 48) return tr('{n}h ago', {'n': h});
  return tr('{n}d ago', {'n': h ~/ 24});
}

String resetText(int? ms) {
  if (ms == null || ms == 0) return '';
  final left = ms - DateTime.now().millisecondsSinceEpoch;
  if (left <= 0) return tr('resets now');
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const wdZh = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  final when = left > 20 * 3600000 ? '${(I18n.lang == 'zh' ? wdZh : wd)[d.weekday - 1]} ${fmtTime(d)}' : fmtTime(d);
  return tr('resets in {time} · {when}', {'time': fmtDuration(left), 'when': when});
}

String truncate(String s, int n) => s.length > n ? '${s.substring(0, n)}…' : s;

String baseName(String p) => p.replaceAll(RegExp(r'/+$'), '').split('/').last;

String extOf(String name) {
  final i = name.lastIndexOf('.');
  return i <= 0 ? '' : name.substring(i + 1).toLowerCase();
}

const taskLabels = {
  'idle': 'idle',
  'working': 'working',
  'done_pending_review': 'in review',
  'addressing_feedback': 'addressing feedback',
  'approved': 'approved',
  'released': 'released',
};

String taskLabel(String s) => tr(taskLabels[s] ?? s);

const approvalModes = [
  ('bypass', 'Fully autonomous', 'Never asks. The agent reads, edits and runs commands on its own.'),
  ('auto', 'Auto review', "The CLI's own reviewer approves safe steps; risky ones come to you. (Claude: auto mode · Codex: on-request)"),
  (
    'accept_edits',
    'Auto-approve edits',
    'File edits go through; shell commands and other tools wait for you. (Claude; Codex asks for everything)',
  ),
  ('ask', 'Ask me every step', 'Every edit and command waits for your approval.'),
];

String modeLabel(String mode) {
  for (final m in approvalModes) {
    if (m.$1 == mode) return tr(m.$2);
  }
  return mode;
}

const modelSuggestions = {
  'claude': ['opus', 'sonnet', 'haiku', 'fable', 'claude-opus-5-5', 'claude-sonnet-5-5', 'claude-haiku-5-5', 'claude-fable-5-2'],
  // Codex model ids as its app-server lists them (model/list)
  'codex': ['gpt-6.2-sol', 'gpt-6.2-astra', 'gpt-6.1-terra', 'gpt-6-luna'],
  // Antigravity model ids as `agy models` lists them (agy refuses any other name)
  'gemini': ['gemini-4-neon-high', 'gemini-4-carbon-high', 'gemini-4-hydrogen-high', 'gemini-4-argon-high', 'gemini-3.8-flash-medium', 'gemini-pro-orchestrator'],
};

const effortOptions = {
  'claude': ['low', 'medium', 'high', 'xhigh', 'max'],
  'codex': ['low', 'medium', 'high', 'xhigh', 'max'],
  'gemini': <String>[],
  // Other agent CLIs have no common reasoning-effort flag
  'custom': <String>[],
  'api': ['minimal', 'low', 'medium', 'high'],
};

/// A preset role: what the team protocol keys on (the English value, matched by the backend's
/// role practices and reviewer check), and how it is shown.
class RolePreset {
  const RolePreset(this.value, this.label, this.what, {this.reviewer = false, this.group = 'research'});
  final String value;
  final String label;
  /// What the role is told to do (backend/adapters/role-practices.ts)
  final String what;
  /// Reviewer-like: approved when it signals done, approves the others (backend/shared/roles.ts)
  final bool reviewer;
  final String group;
}

/// The original author's roles plus the research roles. Each carries its own practices and
/// completion criteria in the backend, so pick one of these rather than inventing a name.
const rolePresets = [
  RolePreset('Lead Writer & Literature Researcher', '调研与主笔', 'Background research, literature and writing; reviewed by the editor'),
  RolePreset('Literature Researcher', '文献调研', 'Systematic searches, verified references, evidence map and gaps'),
  RolePreset('Lead Writer', '主笔', 'Writes the manuscript from verified results and references'),
  RolePreset('Bioinformatics Analyst', '生信分析', 'Planned, reproducible analysis; every number traced to a script'),
  RolePreset('Statistician', '统计分析', 'Statistics, tables and figures; effect sizes with 95% CI'),
  RolePreset('Meta-analysis Statistician', 'Meta 分析', 'Data extraction, pooled effects, heterogeneity, bias'),
  RolePreset('Chief Editor (Reviewer)', '主编·审核', 'Reviews everyone\'s work, gates each stage, approves', reviewer: true),
  RolePreset('Methods Reviewer', '方法学审稿', 'Reporting checklists, bias, statistics review', reviewer: true),
  RolePreset('Grant Reviewer', '评审专家', 'Reviews a proposal or grant as a panel member would', reviewer: true),
  RolePreset('Software Engineer', '软件工程师', 'Implements with tests; needs reviewer and QA approval', group: 'software'),
  RolePreset('Code Reviewer', '代码评审', 'Reviews code for correctness and security, approves', reviewer: true, group: 'software'),
  RolePreset('QA Engineer', '测试', 'Tests on the real platform, reports and verifies bugs', reviewer: true, group: 'software'),
  RolePreset('UI/UX Designer', '设计师', 'Specs and visual checks of the implementation', group: 'software'),
  RolePreset('Tech Lead', '技术负责人', 'Splits the work, resolves conflicts, integration quality', reviewer: true, group: 'software'),
];

RolePreset? rolePresetOf(String value) {
  final v = value.trim().toLowerCase();
  for (final p in rolePresets) {
    if (p.value.toLowerCase() == v) return p;
  }
  return null;
}

/// Role names for free-text suggestions
final roleSuggestions = [for (final p in rolePresets) p.value];

const agentTypes = ['claude', 'codex', 'gemini', 'custom', 'api'];

String agentTypeName(String t) => switch (t) {
  'gemini' => 'antigravity (gemini)',
  'custom' => tr('Other agent CLI (Qwen Code, Kimi, iFlow…)'),
  'api' => tr('Other (OpenAI-compatible API)'),
  _ => t,
};

/// Agents that run unattended (no step approvals): Antigravity and other CLIs
bool unattendedType(String t) => t == 'gemini' || t == 'custom';

/// The vendor name of an agent type, for one-line team summaries ("Codex 调研 · Gemini 分析")
String agentShortName(String t) => switch (t) {
  'claude' => 'Claude',
  'codex' => 'Codex',
  'gemini' => 'Gemini',
  'custom' => 'CLI',
  'api' => 'API',
  _ => t,
};
