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
    'Reviews': '交叉审核',
    'Network proxy': '网络代理',
    'Use a local proxy for agents': '让 agent 通过本机代理联网',
    'Claude, Codex and Gemini (and the quota checks) go through 127.0.0.1:<port>. Applies to agents started from now on.':
        'Claude、Codex、Gemini（以及额度查询）都走 127.0.0.1:<端口>。对之后启动的 agent 生效。',
    'Proxy port': '代理端口',
    'The HTTP / mixed port of your proxy app (Clash, V2Ray…)': '代理软件（Clash、V2Ray 等）的 HTTP / 混合端口',
    'Proxy port must be a whole number from 1 to 65535': '代理端口必须是 1–65535 的整数',
    'Proxy off: agents started from now on connect directly': '代理已关闭：之后启动的 agent 直接联网',
    'Proxy saved, but nothing is listening on 127.0.0.1:{port} — start your proxy app or check the port':
        '代理已保存，但 127.0.0.1:{port} 上没有程序在监听——请打开代理软件或检查端口',
    'Proxy on: agents started from now on use 127.0.0.1:{port}': '代理已开启：之后启动的 agent 走 127.0.0.1:{port}',
    'Worker (writes and builds)': 'Worker（主力编写/开发）',
    'Code Reviewer (code and science review)': 'Code Reviewer（代码与科学审查）',
    'Reviewer (peer review)': 'Reviewer（审稿专家）',
    'QA Engineer (verification)': 'QA Engineer（质检验证）',
    'Needs your ruling': '待你裁决',
    'Under review': '审核中',
    'Revising': '修改中',
    'Passed': '已通过',
    'Ruled': '已裁决',
    'Accept': '接受',
    'Minor revision': '小修',
    'Major revision': '大修',
    'Reject': '拒绝',
    'No reviews yet. When an agent finishes a proposal, analysis, figure or draft it calls request_review: teammates from other vendors check it independently, and anything they disagree on comes here for you to decide.':
        '还没有审核。agent 完成开题、分析、图表或草稿后会发起交叉审核：由其他厂家的 agent 独立复核，意见不一致的会出现在这里由你裁决。',
    'Each deliverable is checked independently by agents of other vendors. You only need to rule on the ones they disagree on.':
        '每项成果都由其他厂家的 agent 独立复核，你只需要裁决有分歧的。',
    'Round {n}': '第 {n} 轮',
    'by {name} ({vendor})': '作者 {name}（{vendor}）',
    'waiting for {names}': '等待 {names}',
    'Notes': '说明',
    'The author disputes the points': '作者不同意审核意见',
    'The author accepts the points': '作者接受审核意见',
    'Your ruling': '你的裁决',
    'Rule': '裁决',
    'Overrule': '改判',
    'Accept as is': '维持原样（通过）',
    'Revise': '需要修改',
    'Rule on {id}': '裁决 {id}',
    'Send ruling': '发送裁决',
    'The work stands; the team moves on.': '成果成立，团队继续下一步。',
    'The author fixes it and asks for another round.': '作者修改后再提交下一轮审核。',
    'Drop it; the team takes another approach.': '放弃这一成果，团队换一种做法。',
    'Which points stand, which do not, and why (sent to the author and reviewers)': '哪些意见成立、哪些不成立、理由（会发给作者和审核者）',
    'Ruling sent': '裁决已发送',
    'Reviewers disagree': '审核者意见不一致',
    "The author disputes the reviewers' points": '作者不同意审核意见',
    'proposal': '开题',
    'literature': '文献',
    'analysis': '分析',
    'statistics': '统计',
    'figure': '图表',
    'manuscript': '稿件',
    'code': '代码',
    'other': '其他',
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
    'Terminal': '终端',
    'Research templates': '研究模板',
    'Check references': '核查参考文献',
    'Check references…': '核查参考文献…',
    'Reference check': '参考文献核查',
    'Check': '核查',
    'Paste a reference list (one per line or numbered), or a whole manuscript with a References / 参考文献 section.':
        '粘贴参考文献列表（每行一条或带编号），或带有 References / 参考文献 部分的整篇稿件。',
    'Paste the references first': '请先粘贴参考文献',
    'Looking every reference up in Crossref and PubMed…': '正在 Crossref 和 PubMed 中逐条查找…',
    'About a second per reference.': '每条约需 1 秒。',
    'Verified': '已核实',
    'Mismatch': '信息不符',
    'Unconfirmed': '未能确认',
    'Not found': '查无此文',
    'Retracted': '已撤稿',
    'Check failed': '核查失败',
    'no References heading found — every line was taken as a reference': '未找到「参考文献」标题——每一行都按一条文献处理',
    'Closest real work': '最接近的真实文献',
    'Copy report': '复制报告',
    'No published work matches this reference': '没有任何已发表的文献与之匹配',
    'No work with this exact title was found; similar works exist': '没有找到同名文献；存在相似文献',
    'This work has been RETRACTED — do not cite it as evidence': '该文献已被撤稿——不能作为证据引用',
    'the record lists no authors to compare with': '数据库记录未列作者，无法比对',
    'No references found: the document needs a References / 参考文献 section': '没有找到参考文献：文档需要有 References / 参考文献 部分',
    'Skills': '技能',
    'Switch branch': '切换分支',
    'New branch': '新建分支',
    'New branch…': '新建分支…',
    'Branch name': '分支名',
    'Pull': '拉取',
    'Pull (fast-forward only)': '拉取（仅快进）',
    'Push': '推送',
    'Push {branch}?': '推送 {branch}？',
    'Its commits are sent to {remote}.': '它的提交会被发送到 {remote}。',
    '{a} commit(s) to push, {b} to pull': '{a} 个提交待推送，{b} 个待拉取',
    'not pushed': '未推送',
    'draft': '草稿',
    'open': '打开中',
    'merged': '已合并',
    'closed': '已关闭',
    'Create PR': '创建 PR',
    'Push & create PR': '推送并创建 PR',
    'Creating a pull request needs the GitHub CLI: install gh and run gh auth login': '创建 PR 需要 GitHub 命令行工具：请安装 gh 并运行 gh auth login',
    'Title': '标题',
    'Merge into': '合并到',
    "the repository's default branch": '仓库的默认分支',
    'Draft pull request': '作为草稿 PR',
    "The agent's uncommitted work is committed to its branch {branch}, pushed, and a pull request is opened on GitHub.":
        'agent 尚未提交的工作会被提交到它的分支 {branch}，推送后在 GitHub 上创建 PR。',
    'The branch {branch} is pushed and a pull request is opened on GitHub. Uncommitted changes are not included: commit them first.':
        '分支 {branch} 会被推送，并在 GitHub 上创建 PR。未提交的改动不会包含在内，请先提交。',
    'A title is required': '请填写标题',
    'Pull request created': 'PR 已创建',
    'Work of {name}': '{name} 的工作',
    'New terminal': '新建终端',
    'Project folder': '项目目录',
    'ended': '已结束',
    'The shell ended': 'shell 已结束',
    "A shell in the project folder (or an agent's workspace), with your own rights — outside the project sandbox.":
        '在项目目录（或某个 agent 的独立工作区）里打开 shell，使用你自己的权限，不受项目沙盒限制。',
    'Showing': '查看',
    'Nothing to merge: the workspace has no changes': '没有可合并的内容：工作区没有改动',
    'Already up to date': '已是最新',
    'Pulled the latest changes': '已拉取最新改动',
    'Resolve the conflicts in the main folder': '请在主目录里处理冲突',
    'Main project folder': '项目主目录',
    'Workspace of {name}': '{name} 的独立工作区',
    'Merge into main folder': '合并到主目录',
    'Merge the work of {name}?': '合并 {name} 的工作？',
    "Its changes arrive in the main project folder as uncommitted changes, for you to review and commit in Changes. Files you are editing yourself are never overwritten: the merge stops instead.":
        '它的改动会以「未提交改动」的形式进入项目主目录，供你在「改动」里检查后再提交。你自己正在改的文件不会被覆盖：遇到这种情况合并会停下。',
    'Merge': '合并',
    'Delete the workspace of {name}?': '删除 {name} 的独立工作区？',
    'Its checkout and branch are deleted. Work that was not merged is lost.': '它的工作副本和分支会被删除，尚未合并的工作会丢失。',
    'Delete workspace': '删除工作区',
    'own workspace': '独立工作区',
    'Branch': '分支',
    'Own workspace (git worktree)': '独立工作区（git worktree）',
    'Works in its own copy on its own branch, so parallel agents never overwrite each other; you merge its work. Needs a git repository with a commit.':
        '在自己的副本和分支里工作，多个 agent 并行也不会互相覆盖；由你来合并它的工作。需要项目是已有提交的 Git 仓库。',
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
    'About Synetheon': '关于 Synetheon（智谕）',
    'Synetheon': '智谕',
    'Add Agent': '添加 Agent',
    "Tutorial": "新手教程",
    "Replay the tutorial": "重新播放新手教程",
    "Skip the tour": "跳过教程",
    "Skip": "跳过",
    "Back": "上一步",
    "Next": "下一步",
    "Got it": "开始使用",
    "Start with a team": "从一个团队开始",
    "Pick a project folder, say what the team should achieve and choose a template. Different AIs take the roles — research, analysis, review — and plan the work together.": "选一个项目文件夹，写下团队要完成的目标，再挑一个模板。不同的 AI 各司其职——调研、分析、审核——一同谋划分工。",
    "Sessions and project files": "会话与项目文件",
    "Every team is a session: active, paused and archived ones are listed here, each with its ··· menu. Below, the project's files — click one to preview it.": "每个团队就是一个会话：进行中、已暂停、已归档的都列在这里，各有「···」菜单。下方是项目文件，点一下即可预览。",
    "Your plans at a glance": "套餐用量，一目了然",
    "One ring per logged-in agent CLI: how much of its plan is used. Near the limit it turns red; an agent that runs out is paused and resumes by itself when the plan resets.": "每个已登录的 CLI 一个圆环，显示套餐用了多少。接近上限会变红；用完的 agent 会自动暂停，额度重置后自行恢复。",
    "Preview anything": "万物皆可预览",
    "Figures (PNG, TIFF, PDF…), Word and Excel files, slides, notebooks, audio and video open here — from the explorer, the chat or the Changes tab.": "图片（PNG、TIFF、PDF……）、Word 与 Excel、幻灯片、笔记本、音视频都在这里打开——从资源管理器、群聊或「改动」页点进来皆可。",
    "Make it yours": "随心而设",
    "Language, light or dark, the typeface, plan gauges, model providers and agent CLIs. This tour can be replayed from here.": "语言、日夜间、字体、用量表、模型接入与 CLI 工具都在这里；新手教程也可以从这里重新播放。",
    "Everything the team does": "团队的一举一动",
    "Chat, every tool call in Activity, file Changes, each Agent, the Plan, Cross-review verdicts, shared Knowledge and Usage — one tab each.": "群聊、活动里的每一次工具调用、文件改动、每位 Agent、计划、交叉审核结论、共享知识库与用量——各占一页。",
    "You stay in charge": "大事由你定夺",
    "Pause or resume the whole team, raise your hand to interrupt, add an agent, or end the session.": "随时暂停或继续整个团队、举手打断、添加成员，或结束会话。",
    "Talk to the team": "与团队对话",
    "Write to everyone or to one agent. When a decision is yours — a topic, a plan, a final draft — they ask here and wait for your answer.": "可以发给所有人，也可以只发给某一位。需要你拍板的事——选题、方案、终稿——他们会在这里问你，并等你回复。",

    'Typeface': '字体',
    'Songti (宋体)': '宋体', 'Heiti (黑体)': '黑体', 'Kaiti (楷体)': '楷体', 'Fangsong (仿宋)': '仿宋', 'Yuanti (圆体)': '圆体',
    'Lantinghei (兰亭黑)': '兰亭黑', 'Libian (隶变)': '隶变', 'Weibei (魏碑)': '魏碑', 'Xingkai (行楷)': '行楷', 'Hannotate (手札)': '手札',
    'Show plan usage in the top bar': '在顶栏显示套餐用量',
    'One gauge per logged-in agent CLI; click it for the details.': '每个已登录的 CLI 一个圆环；点击查看详情。',
    'Different AIs as one team: they plan, divide the work, check each other and stop for your decisions.': '不同的 AI 同为一队：共谋其策，分任其事，互审其功，大事由你定夺。',
    'Or pick a session on the left.': '或在左侧选择一个会话。',
    'Based on multiagents by Arman Andreasyan (MIT), github.com/zetbrush/multiagents.':
        '基于 Arman Andreasyan 的开源项目 multiagents（MIT 许可）改写：github.com/zetbrush/multiagents。',
    'Works with Claude Code, Codex and Gemini/Antigravity; not affiliated with Anthropic, OpenAI or Google.':
        '可配合 Claude Code、Codex 和 Gemini/Antigravity 使用；与 Anthropic、OpenAI、Google 无关联。',
    'Gemini models': 'Gemini 模型',
    'Claude and GPT models': 'Claude 与 GPT 模型',
    'Antigravity did not report its quota. Run `agy` once to sign in.': 'Antigravity 没有返回额度。请先运行一次 `agy` 登录。',
    'Nobody is online: the message waits until an agent runs': '当前没有在线的 agent：消息会等到 agent 运行时送达',
    'No agent to broadcast to (all released)': '没有可广播的 agent（都已释放）',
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
    // Agent CLIs and model providers
    'Manage providers…': '管理模型接入…',
    'Other agent CLI (Qwen Code, Kimi, iFlow…)': '其他 CLI（Qwen Code、Kimi、iFlow…）',
    'Other agent CLIs run unattended (their own auto-approve flag); step approvals need Claude or Codex. The project sandbox still applies.': '其他 CLI 无人值守运行（用各自的自动批准参数），逐步审批只有 Claude 和 Codex 支持。项目沙盒照样生效。',
    'No agent CLI configured': '还没有配置 CLI',
    'Manage CLIs…': '管理 CLI…',
    'Not installed. Install: {cmd}': '未安装。安装命令：{cmd}',
    'Runs one turn per message (it ends its turn and is started again when a message arrives).': '每条消息跑一轮：一轮结束后待命，有新消息再自动启动。',
    'Model source': '模型来源',
    'Anthropic (your Claude login)': 'Anthropic（你的 Claude 账号）',
    'Or run Claude Code on DeepSeek, Kimi, GLM, Qwen, MiniMax… (a model provider with an Anthropic-compatible URL).': '也可以让 Claude Code 跑在 DeepSeek、Kimi、GLM、通义千问、MiniMax 等模型上（需要在模型接入里填 Anthropic 兼容地址）。',
    "Claude Code with its own tools, on {name}'s models.": '用 Claude Code 自带的工具，跑 {name} 的模型。',
    'Passed to the CLI as its model option. Applies when the agent next starts.': '作为模型参数传给 CLI，agent 下次启动时生效。',
    'Pick which CLI to run (Manage CLIs…)': '请选择要运行的 CLI（管理 CLI…）',
    '{name} is not installed. Install: {cmd}': '{name} 未安装。安装命令：{cmd}',
    '{name}: pick which CLI to run (Manage CLIs…)': '{name}：请选择要运行的 CLI（管理 CLI…）',
    '{name}: {cli} is not installed. Install: {cmd}': '{name}：{cli} 未安装。安装命令：{cmd}',
    'Model providers': '模型接入',
    'Model providers…': '模型接入…',
    'Anthropic-compatible URL': 'Anthropic 兼容地址',
    "Optional. With it, Claude Code agents can run on this provider's models (Claude agent → Model source). Presets follow the vendors' docs as of 2026-11; check them there.": '选填。填了之后 Claude Code agent 可以跑这家的模型（Claude agent → 模型来源）。预设地址按各厂商 2026 年 11 月的文档填写，请以厂商文档为准。',
    'Claude Code ready': '可用于 Claude Code',
    'Qwen (DashScope)': '通义千问（阿里云百炼）',
    'Kimi (Moonshot)': 'Kimi（月之暗面）',
    'GLM (Zhipu)': '智谱 GLM',
    'Doubao (Volcengine Ark)': '豆包（火山方舟）',
    'Baidu Qianfan': '百度千帆',
    'Tencent Hunyuan': '腾讯混元',
    'StepFun': '阶跃星辰',
    'SiliconFlow': '硅基流动',
    'Ollama (local)': 'Ollama（本地）',
    'Agent CLIs': 'CLI 工具',
    'Agent CLIs…': 'CLI 工具…',
    'Save CLI': '保存 CLI',
    'Any agent CLI that runs a prompt non-interactively can join a team as "Other agent CLI". With MCP support it also gets the team tools (messages, plan, reviews). Each turn is one run of the CLI; a message starts it again.': '任何能非交互执行一段提示词的 agent CLI，都能以「其他 CLI」加入团队；支持 MCP 的还能用团队工具（消息、计划、审核）。每一轮就是运行一次 CLI，来了消息会再次启动。',
    'not installed': '未安装',
    'preset not yet tried here': '预设未在本机试过',
    'Copy install command': '复制安装命令',
    'Copied: {cmd}': '已复制：{cmd}',
    'Running…': '运行中…',
    'Try it': '试运行',
    'Path': '路径',
    'Add a CLI': '添加 CLI',
    'Edit preset': '编辑预设',
    'New CLI': '新建 CLI',
    'Preset restored': '已恢复预设',
    'This preset has not been edited': '这个预设没有改过',
    'Restore preset': '恢复预设',
    'Vendor': '厂商',
    'Command': '命令',
    'The executable, found on your PATH (or an absolute path).': '可执行文件名，从 PATH 里查找（也可以写绝对路径）。',
    'Arguments': '参数',
    "One argument per line. {prompt} is the task, {mcp_file} the MCP config file, {cwd} the project folder. Include the CLI's non-interactive and auto-approve flags.": '每行一个参数。{prompt} 是任务内容，{mcp_file} 是 MCP 配置文件，{cwd} 是项目目录。记得加上该 CLI 的非交互和自动批准参数。',
    'Model arguments': '模型参数',
    'Added only when the agent has a model set.': '只在 agent 设置了模型时才加上。',
    'Team tools (MCP)': '团队工具（MCP）',
    'MCP config file in the arguments ({mcp_file})': '通过参数传 MCP 配置文件（{mcp_file}）',
    'Settings file in the project (mcpServers)': '写进项目里的配置文件（mcpServers）',
    'opencode.json in the project': '项目里的 opencode.json',
    'No MCP support (no team tools)': '不支持 MCP（没有团队工具）',
    'Settings file': '配置文件',
    'Inside the project; the team-tools server is merged under "mcpServers".': '项目内的路径，团队工具会合并到其中的 "mcpServers" 下。',
    'Plain text': '纯文本',
    'JSON lines (stream-json)': 'JSON 行（stream-json）',
    'State folders': '状态目录',
    'Folders in your home folder the CLI writes its own state to (login, sessions). The project sandbox lets it write there; one per line.': 'CLI 在你主目录下存放自身状态（登录、会话）的目录，每行一个。项目沙盒会放行这些目录的写入。',
    'Environment': '环境变量',
    'Models': '模型',
    'Output': '输出',
    // Roles and team templates
    'Compute on a server (SSH)': '在服务器上计算（SSH）',
    'Data downloads and analyses run on the server (more cores and memory, and its network); scripts stay in the project, results and figures come back. Uses a Host from ~/.ssh/config with key login.':
        '数据下载和分析都在服务器上跑（更多核心和内存，也用服务器的网络）；脚本留在项目里，结果和图会同步回来。使用 ~/.ssh/config 里配置了密钥登录的主机。',
    'Test connection': '测试连接',
    'Testing…': '测试中…',
    'Binary file — no text diff. Showing the current version.': '二进制文件，无法显示差异。下面显示的是当前版本。',
    'Team template': '团队模板',
    'No template (set the agents yourself)': '不用模板（自己配置 agent）',
    'Research + Analysis + Review': '调研 + 分析 + 审核（默认）',
    'Custom role': '自定义角色',
    'Preset roles': '预设角色',
    'Custom role…': '自定义角色…',
    ' · approves the others': ' · 负责批准其他人',
    '  (reviewer)': '（审核）',
    'Background research, literature and writing; reviewed by the editor': '背景调研、文献和写作，由主编审核',
    'Systematic searches, verified references, evidence map and gaps': '系统检索、核查过的参考文献、证据图谱与研究空白',
    'Writes the manuscript from verified results and references': '根据核查过的结果和文献撰写稿件',
    'Planned, reproducible analysis; every number traced to a script': '先定计划、可复现的分析，每个数字都能追溯到脚本',
    'Statistics, tables and figures; effect sizes with 95% CI': '统计分析、表格和图，报告效应量与 95% CI',
    'Data extraction, pooled effects, heterogeneity, bias': '数据提取、合并效应、异质性与偏倚',
    "Reviews everyone's work, gates each stage, approves": '审核所有人的工作，把关每个阶段并批准',
    'Reporting checklists, bias, statistics review': '报告规范清单、偏倚与统计审查',
    'Reviews a proposal or grant as a panel member would': '以评审专家的视角审核开题或基金申请',
    'Implements with tests; needs reviewer and QA approval': '写代码并测试，需要评审和测试批准',
    'Reviews code for correctness and security, approves': '审查代码的正确性和安全性并批准',
    'Tests on the real platform, reports and verifies bugs': '在真实平台上测试，报告并复核缺陷',
    'Specs and visual checks of the implementation': '出设计规格，核对实现的视觉效果',
    'Splits the work, resolves conflicts, integration quality': '拆分任务、解决冲突、把关整体集成',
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
      _Rule(RegExp(r'^Merged (\d+) file\(s\) into the main folder as uncommitted changes$'), '已把 {1} 个文件合并到主目录（未提交）'),
      _Rule(RegExp(r'^Merged with (\d+) conflict\(s\) to resolve: (.+)$'), '已合并，有 {1} 处冲突需要处理：{2}'),
      _Rule(RegExp(r'^Removed the workspace of (.+)$'), '已删除 {1} 的独立工作区'),
      _Rule(RegExp(r'^Pushed (.+) to (.+)$'), '已把 {1} 推送到 {2}'),
      _Rule(RegExp(r'^first author differs: the record lists (.+)$', dotAll: true), '第一作者不符：数据库记录为 {1}'),
      _Rule(RegExp(r'^year differs: the record says (\d+)$'), '年份不符：数据库记录为 {1}'),
      _Rule(RegExp(r'^year is off by one \(online vs print\?\): the record says (\d+)$'), '年份差一年（网络首发与纸质出版？）：数据库记录为 {1}'),
      _Rule(RegExp(r'^journal differs: the record says "(.+)"$'), '期刊不符：数据库记录为《{1}》'),
      _Rule(RegExp(r'^title differs \(similarity (\d+)%\): the record is "(.+)"$', dotAll: true), '题名不符（相似度 {1}%）：数据库记录为「{2}」'),
      _Rule(RegExp(r'^DOI (\S+) does not exist \(Crossref and PubMed have no record of it\)$'), 'DOI {1} 不存在（Crossref 和 PubMed 均无记录）'),
      _Rule(RegExp(r'^PMID (\d+) does not exist in PubMed$'), 'PMID {1} 在 PubMed 中不存在'),
      _Rule(RegExp(r'^Created and switched to (.+)$'), '已创建并切换到 {1}'),
      _Rule(RegExp(r'^Switched to (.+)$'), '已切换到 {1}'),
      _Rule(RegExp(r'^Pull request created: (.+)$'), 'PR 已创建：{1}'),
      _Rule(
        RegExp(r'^The main folder has uncommitted changes to (\d+) of the same file\(s\) \((.+)\)\. Commit or discard them first\.$'),
        '主目录里有 {1} 个相同文件尚未提交（{2}），请先提交或放弃这些改动。',
      ),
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
