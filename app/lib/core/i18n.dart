// Translations. English is the source language and the lookup key, exactly as in
// the web dashboard (backend/dashboard/i18n.js): assets/i18n_zh.json is exported
// from that file, so server-generated text (toasts, activity titles) translates too.
import 'dart:convert';

import 'package:flutter/services.dart';

class _Rule {
  _Rule(this.re, this.template);
  final RegExp re;
  final String template;
}

class I18n {
  static String lang = 'zh';
  static Map<String, String> _zh = {};
  static List<_Rule> _rules = [];

  /// Strings this client adds beyond the web dashboard's dictionary.
  static const Map<String, String> _extra = {
    'Connection': '连接',
    'Server': '服务器',
    'Local backend': '本机后端',
    'Remote server': '远程服务器',
    'Server URL': '服务器地址',
    'Access token': '访问令牌',
    'optional': '可选',
    'Connect': '连接',
    'Start local backend': '启动本机后端',
    'Restart local backend': '重启本机后端',
    'Stop local backend': '停止本机后端',
    'Backend log': '后端日志',
    'Starting local backend…': '正在启动本机后端…',
    'Local backend running': '本机后端运行中',
    'Local backend stopped': '本机后端已停止',
    'Using the dashboard server already running on this port': '使用此端口上已在运行的控制台服务',
    'Backend folder': '后端目录',
    'Choose…': '选择…',
    'Allow LAN access (phones, tablets)': '允许局域网访问（手机、平板）',
    'Requires an access token. Other devices connect to http://<this Mac\'s IP>:<port> with it.':
        '需要设置访问令牌。其他设备使用 http://<本机 IP>:<端口> 和该令牌连接。',
    'Port': '端口',
    'Settings': '设置',
    'Language': '语言',
    'Theme': '主题',
    'Follow system': '跟随系统',
    'Light': '浅色',
    'Dark': '深色',
    'Not connected': '未连接',
    'Cannot reach the server': '无法连接服务器',
    'Retry': '重试',
    'Open in browser': '在浏览器中打开',
    'Copy path': '复制路径',
    'Copied': '已复制',
    'Sessions': '会话',
    'Explorer': '资源管理器',
    'Preview': '预览',
    'Team': '团队',
    'Close': '关闭',
    'Pick a folder': '选择文件夹',
    'Cannot preview: {why}': '无法预览：{why}',
    'Click a file in the explorer or a file name in the chat to preview it here.': '点击资源管理器中的文件或聊天里的文件名，在此预览。',
    'Empty folder': '空文件夹',
    'More': '更多',
    'Name and base URL are required': '名称和 Base URL 为必填项',
    'New messages': '新消息',
    'Newest steps': '最新步骤',
    'No preview for this file type.': '此类文件暂不支持预览。',
    'Quick': '快捷',
    'Session: {id}': '会话：{id}',
    'Show more': '展开全文',
    'Type {id} to confirm': '输入 {id} 以确认',
    'About': '关于',
    'Changes': '改动',
    'Notifications': '通知',
    'Notify me when an agent needs me': 'agent 需要我时通知我',
    'While the window is in the background or closed: approvals, messages to you, the final sign-off.':
        '窗口在后台或已关闭时提醒：待批准的步骤、发给你的消息、等待你最终批准。',
    '{name} is waiting for your approval': '{name} 正在等待你批准',
    '{name} → you': '{name} → 你',
    'This project is not a git repository, so changes cannot be tracked.': '这个项目还不是 Git 仓库，无法追踪改动。',
    'Initialize git': '初始化 Git 仓库',
    '(no branch)': '（无分支）',
    '{n} changed file': '{n} 个文件有改动',
    '{n} changed files': '{n} 个文件有改动',
    'No changes since the last commit.': '自上次提交以来没有改动。',
    'binary': '二进制',
    'Commit message': '提交说明',
    'Discard changes?': '放弃这些改动？',
    'These files go back to the last commit; new files are deleted. This cannot be undone.': '这些文件会恢复到上次提交时的样子，新建的文件会被删除。此操作无法撤销。',
    'Discard': '放弃',
    'Discard all': '放弃全部改动',
    'Discard selected': '放弃所选改动',
    'A commit message is required': '请填写提交说明',
    'Commit': '提交',
    'Commit all': '全部提交',
    'Commit {n} selected': '提交所选 {n} 个',
    'Binary file — no text diff.': '二进制文件，无法显示文本差异。',
    'No text changes.': '没有文本改动。',
    'The diff is too large to show in full.': '差异太大，未完整显示。',
    'About Troika': '关于 Troika（AI听证会）',
    'Based on multiagents by Arman Andreasyan (MIT), github.com/zetbrush/multiagents.':
        '基于 Arman Andreasyan 的开源项目 multiagents（MIT 许可）改写：github.com/zetbrush/multiagents。',
    'Works with Claude Code, Codex and Gemini/Antigravity; not affiliated with Anthropic, OpenAI or Google.':
        '可配合 Claude Code、Codex 和 Gemini/Antigravity 使用；与 Anthropic、OpenAI、Google 无关联。',
    'Gemini models': 'Gemini 模型',
    'Claude and GPT models': 'Claude 与 GPT 模型',
    'Antigravity did not report its quota. Run `agy` once to sign in.': 'Antigravity 没有返回额度。请先运行一次 `agy` 登录。',
    'Nobody is online: the message waits until an agent runs': '当前没有在线的 agent：消息会等到 agent 运行时送达',
    'No unpaused agent to broadcast to': '没有可广播的（未暂停的）agent',
    'project sandbox on': '项目沙盒：开',
    'project sandbox off': '项目沙盒：关',
    'Project sandbox': '项目沙盒',
    'Project sandbox: agents work only inside the project folder; reading or writing outside it needs your approval. Click to switch.':
        '项目沙盒：agent 只能在项目目录内工作，读写目录外的文件需要你批准。点击切换。',
    'Turn the project sandbox off?': '关闭项目沙盒？',
    'Agents may then read and write anywhere your user account can, without asking. Shell commands of running Claude and Gemini agents stay sandboxed until they restart.':
        '关闭后 agent 可以不经询问读写你账户能访问的任何位置。正在运行的 Claude 和 Gemini agent 的命令行沙盒要到重启后才解除。',
    'Turn off': '关闭',
    'Keep agents inside the project folder': '限制 agent 在项目目录内',
    'Project sandbox: reading or writing outside the working directory needs your approval; Gemini agents are blocked from writing outside it.':
        '项目沙盒：读写工作目录以外的文件需要你批准；Gemini agent 无法写入目录以外的位置。',
    'Project sandbox on: agents work inside the project; anything outside needs your approval.': '项目沙盒已开启：agent 在项目目录内工作，目录外的操作需要你批准。',
    'Project sandbox off: agents may work anywhere (Gemini/API shells take it on their next start).':
        '项目沙盒已关闭：agent 可在任意位置工作（Gemini/API 的命令行在下次启动后生效）。',
    'bun was not found. Install bun or set the backend folder in Settings.': '未找到 bun。请安装 bun，或在设置中指定后端目录。',
  };

  static Future<void> load() async {
    try {
      final raw = jsonDecode(await rootBundle.loadString('assets/i18n_zh.json')) as Map<String, dynamic>;
      _zh = (raw['zh'] as Map).map((k, v) => MapEntry(k as String, v as String));
      _rules = [
        for (final r in (raw['rules'] as List))
          if (_compile(r) case final rule?) rule,
      ];
    } catch (_) {
      _zh = {};
      _rules = [];
    }
    _zh.addAll(_extra);
    // Server text this client knows that the web dictionary does not (checked first)
    _rules.insertAll(0, [
      _Rule(RegExp(r'^Outside the project · (.+)$', dotAll: true), '越界 · {1}'),
      _Rule(RegExp(r'^(Gemini models|Claude and GPT models) · (.+)$'), '{1} · {2}'),
      _Rule(RegExp(r'^Broadcast to (\d+) agent\(s\); queued for (\d+) offline agent\(s\)$'), '已广播给 {1} 个 agent；{2} 个离线 agent 的消息已排队'),
      _Rule(RegExp(r'^Antigravity did not report its quota: (.+)$', dotAll: true), 'Antigravity 没有返回额度：{1}'),
      _Rule(RegExp(r'^This is outside the project directory \((.+?)\) and a person denied it(.*)$', dotAll: true), '这超出了项目目录（{1}），已被拒绝{2}'),
    ]);
  }

  static _Rule? _compile(dynamic r) {
    try {
      return _Rule(RegExp(r['re'] as String, dotAll: r['s'] == true, caseSensitive: r['i'] != true, unicode: true), r['t'] as String);
    } catch (_) {
      return null; // a JS-only construct; the string stays in English
    }
  }

  static String? _matchRule(String s) {
    for (final rule in _rules) {
      final m = rule.re.firstMatch(s);
      if (m == null) continue;
      return rule.template.replaceAllMapped(RegExp(r'\{(\d)\}'), (g) {
        final i = int.parse(g[1]!);
        final v = i <= m.groupCount ? (m.group(i) ?? '') : '';
        // Captured fragments may themselves be known phrases ("Waiting for approval · Outside the project · …")
        return _zh[v] ?? (v.isNotEmpty && v != s ? _matchRule(v) : null) ?? v;
      });
    }
    return null;
  }

  static String locale() => lang == 'zh' ? 'zh-CN' : 'en-US';
}

/// Translate [en] and fill `{name}` placeholders. Unknown strings stay English.
String tr(String? en, [Map<String, Object?>? vars]) {
  var s = en ?? '';
  if (I18n.lang == 'zh' && s.isNotEmpty) s = I18n._zh[s] ?? I18n._matchRule(s) ?? s;
  if (vars != null) {
    s = s.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => vars.containsKey(m[1]) ? '${vars[m[1]] ?? ''}' : m[0]!);
  }
  return s;
}
