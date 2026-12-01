import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/controller.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'dialogs.dart';
import 'tour.dart';
import 'widgets.dart';

class ChatSender {
  ChatSender(this.key, this.name, {this.role, this.color = Palette.grey, this.slot, this.me = false});
  final String key, name;
  final String? role;
  final Color color;
  final Slot? slot;
  final bool me;
}

ChatSender senderOf(DashboardState s, Message m) {
  if (m.fromId == 'human') return ChatSender('human', tr('You'), me: true);
  if (m.fromId == 'orchestrator' || m.fromId == '__orchestrator__') {
    return ChatSender('orchestrator', tr('Orchestrator'), role: tr('system'));
  }
  if (m.fromId == 'cli') return ChatSender('cli', 'CLI');
  Slot? slot = s.slotById(m.fromSlotId);
  if (slot == null) {
    for (final x in s.slots) {
      if (x.peerId == m.fromId) slot = x;
    }
  }
  if (slot != null) return ChatSender('slot:${slot.id}', slot.name, role: slot.role, color: Palette.slot(slot.id), slot: slot);
  return ChatSender('peer:${m.fromId}', m.raw['from_display_name'] as String? ?? m.fromId);
}

String recipientOf(DashboardState s, Message m) {
  final slot = s.slotById(m.toSlotId);
  if (slot != null) return slot.name;
  if (m.toId == 'human') return tr('You');
  if (m.toId == 'orchestrator' || m.toId == '__orchestrator__') return tr('Orchestrator');
  return m.raw['to_display_name'] as String? ?? m.toId;
}

String systemText(Message m) {
  final t = m.text;
  try {
    final j = jsonDecode(t);
    if (j is Map) {
      if (m.type == 'control' && j['action'] != null) {
        return '${tr('${j['action']}')}${j['reason'] != null ? ' — ${tr('${j['reason']}')}' : ''}';
      }
      if (m.type == 'role_assignment' && j['role'] != null) return tr('role set to {role}', {'role': j['role']});
      if (m.type == 'rename' && j['display_name'] != null) return tr('renamed to {name}', {'name': j['display_name']});
    }
  } catch (_) {}
  if (t.startsWith('[HOLD — Q&A MODE]')) return tr('Q&A mode started — work is on hold');
  if (t.startsWith('[RESUME]')) return tr('Q&A mode ended — work resumes');
  return t.replaceAll(RegExp(r'\s+'), ' ');
}

class ChatItem {
  ChatItem(this.m, this.to);
  final Message m;
  final Set<String> to;
}

/// Messages in display order; one-to-many sends (broadcasts, done notices) fold into one item.
List<ChatItem> chatItems(AppController app, DashboardState s) {
  var msgs = s.messages;
  if (!app.showSystem) msgs = msgs.where((m) => !m.isSystem).toList();
  final f = app.chatFilter;
  if (f != null) {
    final peer = s.slotById(f)?.peerId;
    msgs = msgs.where((m) => m.fromSlotId == f || m.toSlotId == f || (peer != null && (m.fromId == peer || m.toId == peer))).toList();
  }
  final items = <ChatItem>[];
  for (final m in msgs) {
    final prev = items.isEmpty ? null : items.last;
    if (prev != null &&
        prev.m.fromId == m.fromId &&
        prev.m.text == m.text &&
        prev.m.type == m.type &&
        (m.sentAt.difference(prev.m.sentAt).inMilliseconds).abs() < 5000) {
      prev.to.add(recipientOf(s, m));
      continue;
    }
    items.add(ChatItem(m, {recipientOf(s, m)}));
  }
  return items;
}

class ChatPanel extends StatefulWidget {
  const ChatPanel({super.key, required this.app});
  final AppController app;
  @override
  State<ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<ChatPanel> {
  final _scroll = ScrollController();
  final _expanded = <int>{};
  final _openNotes = <int>{};
  bool _showJump = false;
  int _lastCount = 0;
  String? _lastSid;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_atBottom && _showJump) setState(() => _showJump = false);
    });
  }

  bool get _atBottom => !_scroll.hasClients || _scroll.position.maxScrollExtent - _scroll.offset < 80;

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final theme = Theme.of(context);
    final items = chatItems(app, s);
    final sigCount = items.length;
    if (_lastSid != s.sessionId) {
      _lastSid = s.sessionId;
      _expanded.clear();
      _toBottom();
    } else if (sigCount != _lastCount) {
      if (_atBottom) {
        _toBottom();
      } else if (sigCount > _lastCount) {
        _showJump = true;
      }
    }
    _lastCount = sigCount;

    final busy = [
      for (final e in app.live.entries)
        if (e.value.busy && s.slotById(e.key) != null) (s.slotById(e.key)!, e.value),
    ];
    if (busy.isNotEmpty && _atBottom) _toBottom();

    final rows = <Widget>[];
    DateTime? lastDay;
    String? lastSender;
    DateTime lastTime = DateTime(0);
    for (final it in items) {
      final m = it.m;
      final day = DateTime(m.sentAt.year, m.sentAt.month, m.sentAt.day);
      if (day != lastDay) {
        lastDay = day;
        rows.add(_DaySep(fmtDay(m.sentAt)));
        lastSender = null;
      }
      final sender = senderOf(s, m);
      if (m.isSystem) {
        final target = it.to.length > 1 ? tr('everyone') : it.to.first;
        final open = _openNotes.contains(m.id);
        rows.add(
          Center(
            child: HoverInk(
              onTap: () => setState(() => open ? _openNotes.remove(m.id) : _openNotes.add(m.id)),
              child: Tooltip(
                message: '${fmtTime(m.sentAt)} · ${m.type}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 24),
                  child: Text(
                    '${sender.name} → $target: ${systemText(m)}',
                    maxLines: open ? null : 1,
                    overflow: open ? null : TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: theme.hintColor),
                  ),
                ),
              ),
            ),
          ),
        );
        lastSender = null;
        continue;
      }
      final cont = lastSender == sender.key && m.sentAt.difference(lastTime).inMinutes < 3 && it.to.length == 1;
      lastSender = sender.key;
      lastTime = m.sentAt;
      final toLabel = m.type == 'broadcast' || it.to.length > 2 ? tr('everyone') : it.to.join(', ');
      final long = !_expanded.contains(m.id) && (m.text.length > 1500 || '\n'.allMatches(m.text).length > 24);
      rows.add(
        _MessageRow(
          app: app,
          sender: sender,
          message: m,
          toLabel: toLabel,
          cont: cont,
          collapsed: long,
          onExpand: () => setState(() => _expanded.add(m.id)),
        ),
      );
    }
    for (final (slot, l) in busy) {
      rows.add(_LiveRow(app: app, slot: slot, live: l));
    }

    return Column(
      children: [
        KeyedSubtree(key: TourKeys.chatToolbar, child: _ChatToolbar(app: app, count: items.length)),
        Expanded(
          child: Stack(
            children: [
              if (items.isEmpty && busy.isEmpty)
                EmptyNote(tr('No messages yet. Say something to the team below.'))
              else
                SelectionArea(
                  child: ListView(key: TourKeys.chatList, controller: _scroll, padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: rows),
                ),
              if (_showJump)
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: FilledButton.tonal(
                      onPressed: () {
                        setState(() => _showJump = false);
                        _toBottom();
                      },
                      child: Text('${tr('New messages')} ↓'),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Composer(app: app, onSent: _toBottom),
      ],
    );
  }
}

class _ChatToolbar extends StatelessWidget {
  const _ChatToolbar({required this.app, required this.count});
  final AppController app;
  final int count;
  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(
        children: [
          Checkbox(value: app.showSystem, onChanged: (v) => app.setShowSystem(v ?? false)),
          Text(tr('system messages'), style: const TextStyle(fontSize: 12.5)),
          const SizedBox(width: 12),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Pick<int?>(
                value: app.chatFilter,
                items: [(null, tr('everyone')), for (final sl in s.slots) (sl.id, '${sl.name}${sl.role != null ? ' · ${sl.role}' : ''}')],
                onChanged: (v) {
                  app.chatFilter = v;
                  app.refresh();
                },
              ),
            ),
          ),
          const Spacer(),
          Text(
            tr(count == 1 ? '{n} message' : '{n} messages', {'n': count}),
            style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
          ),
        ],
      ),
    );
  }
}

class _DaySep extends StatelessWidget {
  const _DaySep(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(label, style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}

const _kindColors = {
  'task_complete': Palette.purple,
  'review_request': Palette.purple,
  'feedback': Color(0xFFB0602F),
  'approval': Palette.green,
  'broadcast': Palette.cyan,
};

class _MessageRow extends StatelessWidget {
  const _MessageRow({
    required this.app,
    required this.sender,
    required this.message,
    required this.toLabel,
    required this.cont,
    required this.collapsed,
    required this.onExpand,
  });
  final AppController app;
  final ChatSender sender;
  final Message message;
  final String toLabel;
  final bool cont, collapsed;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = message.type != 'chat' ? message.type : null;
    final avatar = sender.slot != null
        ? Avatar.slot(sender.slot!)
        : sender.me
        ? const HumanAvatar()
        : Avatar(name: sender.name, color: sender.color);
    final bubbleColor = sender.me
        ? theme.colorScheme.primary.withValues(alpha: theme.brightness == Brightness.dark ? 0.22 : 0.09)
        : theme.colorScheme.surfaceContainerHigh;
    final kindColor = _kindColors[kind];
    Widget body = RichMd(message.text, app: app, selectable: false);
    if (collapsed) {
      body = Stack(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            // Clipped, not scrollable: "Show more" reveals the rest
            child: SingleChildScrollView(physics: const NeverScrollableScrollPhysics(), child: body),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              alignment: Alignment.bottomCenter,
              padding: const EdgeInsets.only(top: 30),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [bubbleColor.withValues(alpha: 0), theme.colorScheme.surface],
                ),
              ),
              child: TextButton(onPressed: onExpand, child: Text(tr('Show more'))),
            ),
          ),
        ],
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: cont ? 2 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 36, child: cont ? null : avatar),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!cont)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(sender.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                        if (sender.role != null) Text(sender.role!, style: TextStyle(fontSize: 12, color: theme.hintColor)),
                        Text('→ $toLabel', style: TextStyle(fontSize: 12, color: theme.hintColor)),
                        if (kind != null) Badge2(tr(kind.replaceAll('_', ' ')), color: kindColor ?? Palette.grey),
                        Text(fmtTime(message.sentAt), style: TextStyle(fontSize: 11.5, color: theme.hintColor)),
                      ],
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: bubbleColor,
                    borderRadius: BorderRadius.circular(10),
                    border: kindColor != null ? Border(left: BorderSide(color: kindColor, width: 3)) : null,
                  ),
                  child: body,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _livePhase = {'waiting': 'Working', 'thinking': 'Thinking', 'writing': 'Writing a reply', 'tool': 'Running a tool'};

class _LiveRow extends StatelessWidget {
  const _LiveRow({required this.app, required this.slot, required this.live});
  final AppController app;
  final Slot slot;
  final LiveActivity live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = live.phase == 'tool' && live.tool != null
        ? tr('Running {tool}', {'tool': tr(live.tool!)})
        : tr(_livePhase[live.phase] ?? 'Working');
    final hasText = live.text.isNotEmpty && (live.phase == 'thinking' || live.phase == 'writing');
    final since = live.since;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar.slot(slot),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(slot.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                    const SizedBox(width: 8),
                    Text(slot.role ?? '', style: TextStyle(fontSize: 12, color: theme.hintColor)),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(label, style: TextStyle(fontSize: 12.5, color: theme.hintColor)),
                          const SizedBox(width: 8),
                          const _TypingDots(),
                          if (since != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              fmtDuration(DateTime.now().millisecondsSinceEpoch - since),
                              style: TextStyle(fontSize: 11.5, color: theme.hintColor),
                            ),
                          ],
                        ],
                      ),
                      if (hasText) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              tr(live.phase == 'thinking' ? 'Thinking' : 'Reply so far'),
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: theme.hintColor),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: app.toggleLiveExpanded,
                              child: Text(tr(app.liveExpanded ? 'Collapse' : 'Expand'), style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                        ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: app.liveExpanded ? 260 : 60),
                          child: SingleChildScrollView(
                            reverse: true,
                            child: Text(live.text, style: TextStyle(fontSize: 12.5, color: theme.hintColor, height: 1.4)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();
  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1.5),
            child: Opacity(opacity: 0.3 + 0.7 * (((_c.value * 3 - i) % 3) < 1 ? 1 : 0), child: Dot(Theme.of(context).hintColor, size: 5)),
          ),
      ],
    ),
  );
}

const _presets = [
  'Stop editing files and explain your current reasoning.',
  'Do not proceed until human approval.',
  'Summarize your progress and what is left.',
  'List the files you changed and why.',
];

class Composer extends StatefulWidget {
  const Composer({super.key, required this.app, this.onSent});
  final AppController app;
  final VoidCallback? onSent;
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _text = TextEditingController();
  bool _interrupt = false;
  bool _sending = false;
  String? _sid;

  AppController get app => widget.app;
  String get _draftKey => 'composer:${app.sid}';

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      if (app.sid != null) app.saveDraft(_draftKey, _text.text);
    });
  }

  Future<void> _send() async {
    final sid = app.requireSid();
    final text = _text.text.trim();
    if (sid == null || text.isEmpty || _sending) return;
    final to = app.composerTo;
    setState(() => _sending = true);
    final r = await app.run(
      'Send',
      () => app.post('messages/send', {
        'session_id': sid,
        'slot_id': to == 'all' ? 'all' : int.parse(to),
        'text': text,
        'interrupt': to != 'all' && _interrupt,
      }),
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (r != null) {
      _text.clear();
      app.saveDraft('composer:$sid', '');
      widget.onSent?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = app.state!;
    final theme = Theme.of(context);
    if (_sid != s.sessionId) {
      _sid = s.sessionId;
      _text.text = app.draft(_draftKey) ?? '';
    }
    final insert = app.pendingInsert;
    if (insert != null) {
      app.pendingInsert = null;
      final cur = _text.text;
      _text.text = '${cur.isEmpty || cur.endsWith(' ') || cur.endsWith('\n') ? cur : '$cur '}$insert ';
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
    }
    final live = s.liveSlots;
    final target = app.composerTo == 'all' ? null : s.slotById(int.tryParse(app.composerTo));
    if (app.composerTo != 'all' && (target == null || target.released)) app.composerTo = 'all';
    final hint = target != null
        ? '${taskLabel(target.taskState)}${target.paused ? tr(' · paused (held until resume)') : ''}'
        : tr('{n} online', {'n': live.where((x) => x.online && !x.paused).length});
    final archived = s.session?.status == 'archived';

    return Container(
      key: TourKeys.composer,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.dividerColor),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 0),
              child: Row(
                children: [
                  Text(tr('To'), style: TextStyle(fontSize: 12.5, color: theme.hintColor)),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 2,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      key: TourKeys.chatTo,
                      child: Pick<String>(
                        value: target == null ? 'all' : '${target.id}',
                        items: [
                          ('all', tr('Everyone')),
                          for (final sl in live) ('${sl.id}', '${sl.name}${sl.role != null ? ' · ${sl.role}' : ''}'),
                        ],
                        onChanged: (v) => setState(() => app.composerTo = v ?? 'all'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      hint,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: theme.hintColor),
                    ),
                  ),
                  if (target != null && !s.qaMode)
                    Tooltip(
                      message: tr('Stop what this agent is doing so it answers you first'),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(value: _interrupt, onChanged: (v) => setState(() => _interrupt = v ?? false)),
                          Text(tr('Interrupt'), style: const TextStyle(fontSize: 12.5)),
                        ],
                      ),
                    ),
                  const Spacer(),
                  GlassDropdownButton<String>(
                    key: TourKeys.chatQuick,
                    tooltip: tr('Quick messages'),
                    dropdownWidth: 260,
                    onSelected: (t) {
                      _text.text = t;
                      app.composerFocus.requestFocus();
                    },
                    items: [for (final p in _presets) GlassDropdownItem(value: tr(p), label: tr(p))],
                    customButton: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text('⚡ ${tr('Quick')}', style: const TextStyle(fontSize: 12.5)),
                    ),
                  ),
                ],
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: CallbackShortcuts(
                    bindings: {
                      // Enter sends, Shift+Enter is a new line. The IME composing guard keeps a
                      // Chinese/Japanese composition from being sent half-typed.
                      const SingleActivator(LogicalKeyboardKey.enter): () {
                        if (_text.value.composing.isValid) return;
                        _send();
                      },
                      const SingleActivator(LogicalKeyboardKey.enter, shift: true): () {
                        final sel = _text.selection;
                        final t = _text.text;
                        final start = sel.isValid ? sel.start : t.length, end = sel.isValid ? sel.end : t.length;
                        _text.value = TextEditingValue(
                          text: t.replaceRange(start, end, '\n'),
                          selection: TextSelection.collapsed(offset: start + 1),
                        );
                      },
                    },
                    key: TourKeys.chatInput,
                    child: TextField(
                      controller: _text,
                      focusNode: app.composerFocus,
                      minLines: 1,
                      maxLines: 9,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
                        hintText: tr('Message the team… (Enter to send, Shift+Enter for a new line)'),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  // Ink-blue with an ivory arrow by day, gold with an ink arrow at night; never dark on dark
                  key: TourKeys.chatSend,
                  child: IconButton.filled(
                    tooltip: tr('Send'),
                    onPressed: archived || _sending ? null : _send,
                    style: AppButtons.sendButton(context),
                    icon: _sending
                        ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppButtons.onSend(context)))
                        : const Icon(Icons.send_rounded, size: 18),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Session-level actions from the toolbar and banners.
Future<void> gateRelease(BuildContext context, AppController app, String sid, bool approvedOnly) async {
  final s = app.state!;
  final targets = approvedOnly
      ? s.slots.where((x) => x.taskState == 'approved').toList()
      : s.slots.where((x) => !x.released && x.taskState != 'idle').toList();
  if (targets.isEmpty) return app.toast(tr('Nothing to release'), ToastKind.warn);
  final notApproved = targets.where((x) => x.taskState != 'approved').length;
  final ok = await confirmDialog(
    context,
    title: tr(approvedOnly ? 'Release all approved agents?' : 'Release ALL agents?'),
    sid: sid,
    message:
        '${tr('These agents are told their work is complete and disconnect once idle:')}\n'
        '${targets.map((x) => '• ${x.name} — ${taskLabel(x.taskState)}').join('\n')}'
        '${notApproved > 0 ? '\n\n⚠ ${tr('{n} of them are not approved.', {'n': notApproved})}' : ''}',
    confirmLabel: 'Release',
    danger: !approvedOnly,
  );
  if (ok) await app.run('Release', () => app.post('agents/release-all', {'session_id': sid, 'approved_only': approvedOnly}));
}
