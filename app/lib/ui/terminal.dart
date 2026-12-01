// The Terminal tab: shells in the project folder or an agent's workspace.
import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

import '../core/controller.dart';
import '../core/i18n.dart';
import 'tour.dart';
import 'widgets.dart';

const _darkTheme = TerminalThemes.defaultTheme;

const _lightTheme = TerminalTheme(
  cursor: Color(0xFF2F6FDE),
  selection: Color(0x552F6FDE),
  foreground: Color(0xFF24292F),
  background: Color(0xFFFFFFFF),
  black: Color(0xFF24292F),
  red: Color(0xFFCF222E),
  green: Color(0xFF116329),
  yellow: Color(0xFF9A6700),
  blue: Color(0xFF0969DA),
  magenta: Color(0xFF8250DF),
  cyan: Color(0xFF1B7C83),
  white: Color(0xFF6E7781),
  brightBlack: Color(0xFF57606A),
  brightRed: Color(0xFFA40E26),
  brightGreen: Color(0xFF1A7F37),
  brightYellow: Color(0xFF633C01),
  brightBlue: Color(0xFF218BFF),
  brightMagenta: Color(0xFFA475F9),
  brightCyan: Color(0xFF3192AA),
  brightWhite: Color(0xFF8C959F),
  searchHitBackground: Color(0xFFFFDF5D),
  searchHitBackgroundCurrent: Color(0xFF2DA44E),
  searchHitForeground: Color(0xFF24292F),
);

class TerminalPanel extends StatelessWidget {
  const TerminalPanel({super.key, required this.app});
  final AppController app;

  List<GlassDropdownItem<int?>> _targets() {
    final s = app.state!;
    return [
      GlassDropdownItem<int?>(value: null, label: tr('Project folder'), icon: Icons.folder_outlined),
      for (final sl in s.slots)
        if (sl.workspace != null)
          GlassDropdownItem<int?>(value: sl.id, label: tr('Workspace of {name}', {'name': sl.name}), icon: Icons.call_split_rounded),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final terms = app.terminals;
    final hasWorkspaces = app.state!.slots.any((sl) => sl.workspace != null);
    Widget newButton({bool big = false}) {
      final label = Text(tr('New terminal'));
      const icon = Icon(Icons.add_rounded, size: 16);
      if (!hasWorkspaces) {
        return big
            ? FilledButton.icon(onPressed: () => app.openTerminal(), icon: icon, label: label)
            : IconButton(tooltip: tr('New terminal'), icon: icon, onPressed: () => app.openTerminal());
      }
      return big
          ? GlassDropdownButton<int?>(
              tooltip: tr('New terminal'),
              onSelected: (slotId) => app.openTerminal(slotId: slotId),
              items: _targets(),
              customButton: IgnorePointer(
                child: FilledButton.icon(onPressed: () {}, icon: icon, label: label),
              ),
            )
          : GlassDropdownButton<int?>(
              tooltip: tr('New terminal'),
              onSelected: (slotId) => app.openTerminal(slotId: slotId),
              items: _targets(),
              icon: icon,
            );
    }

    if (terms.isEmpty) {
      return EmptyNote(
        tr('A shell in the project folder (or an agent\'s workspace), with your own rights — outside the project sandbox.'),
        action: KeyedSubtree(key: TourKeys.termNew, child: newButton(big: true)),
      );
    }
    final active = terms[app.activeTerminal.clamp(0, terms.length - 1)];
    final dark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 38,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              Expanded(
                child: ListView(
                  key: TourKeys.termTabs,
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var i = 0; i < terms.length; i++)
                      HoverInk(
                        onTap: () {
                          app.activeTerminal = i;
                          app.refresh();
                        },
                        child: Container(
                          padding: const EdgeInsets.only(left: 12, right: 2),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: terms[i] == active ? AppColors.accent(context) : Colors.transparent, width: 2),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.terminal_outlined, size: 14, color: terms[i].exited ? theme.hintColor : null),
                              const SizedBox(width: 6),
                              Text(
                                '${terms[i].title}${terms[i].exited ? ' · ${tr('ended')}' : ''}',
                                style: TextStyle(fontSize: 12.5, color: terms[i].exited ? theme.hintColor : null),
                              ),
                              IconButton(
                                tooltip: tr('Close'),
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close_rounded, size: 14),
                                onPressed: () => app.closeTerminal(i),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              KeyedSubtree(key: TourKeys.termNew, child: newButton()),
            ],
          ),
        ),
        Expanded(
          child: Container(
            key: TourKeys.termBody,
            color: dark ? _darkTheme.background : _lightTheme.background,
            padding: const EdgeInsets.fromLTRB(8, 6, 4, 4),
            child: TerminalView(
              active.terminal,
              key: ObjectKey(active),
              controller: active.controller,
              autofocus: true,
              theme: dark ? _darkTheme : _lightTheme,
              textStyle: const TerminalStyle(
                fontSize: 13,
                fontFamily: 'Menlo',
                fontFamilyFallback: ['SF Mono', 'Monaco', 'PingFang SC', 'monospace'],
              ),
              backgroundOpacity: 1,
              cursorType: TerminalCursorType.block,
            ),
          ),
        ),
      ],
    );
  }
}
