import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/controller.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'dropdown.dart';
import 'style.dart';

export 'dropdown.dart';
export 'style.dart';

/// Status colors shared by badges and dots (GitHub-like, readable in both themes).
class Palette {
  /// Classical mineral tones (松绿 琥珀 朱砂 靛青 紫檀 青瓷), readable on paper and on ink.
  static const green = Color(0xFF3E7B5C);
  static const yellow = Color(0xFFA9782B);
  static const red = Color(0xFFB23A2E);
  static const blue = Color(0xFF2E5A87);
  static const purple = Color(0xFF7A4E7E);
  static const cyan = Color(0xFF3A7F7A);
  static const grey = Color(0xFF857D6E);
  static const slots = [
    Color(0xFF2E5A87),
    Color(0xFF7A4E7E),
    Color(0xFF3E7B5C),
    Color(0xFFB0602F),
    Color(0xFF3A7F7A),
    Color(0xFF9C4A5B),
    Color(0xFFA9782B),
    Color(0xFF5B4E8C),
    Color(0xFF4A6E8F),
    Color(0xFFB23A2E),
  ];
  static Color slot(int id) => slots[id.abs() % slots.length];

  static Color task(String s) => switch (s) {
    'working' => blue,
    'done_pending_review' => purple,
    'addressing_feedback' => const Color(0xFFB0602F),
    'approved' => green,
    'released' => grey,
    _ => grey,
  };
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'[\s_\-]+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters.take(2).toString().toUpperCase();
  return (parts[0].characters.first + parts[1].characters.first).toUpperCase();
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, required this.color, this.size = 32, this.type, this.status});
  final String name;
  final Color color;
  final double size;
  final String? type;
  final Color? status;

  factory Avatar.slot(Slot slot, {double size = 32, Color? status}) =>
      Avatar(name: slot.name, color: Palette.slot(slot.id), size: size, type: slot.agentType, status: status);

  @override
  Widget build(BuildContext context) {
    final glyph = switch (type) {
      'claude' => '✳',
      'codex' => '◎',
      'gemini' => '✦',
      'api' => '⚙',
      'custom' => '▸',
      _ => null,
    };
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: size / 2,
            backgroundColor: color,
            child: Text(
              _initials(name),
              style: TextStyle(color: Colors.white, fontSize: size * 0.36, fontWeight: FontWeight.w600),
            ),
          ),
          if (glyph != null)
            Positioned(
              right: -3,
              bottom: -3,
              child: Container(
                width: size * 0.46,
                height: size * 0.46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Text(
                  glyph,
                  style: TextStyle(fontSize: size * 0.26, height: 1, color: color),
                ),
              ),
            ),
          if (status != null)
            Positioned(
              right: -1,
              top: -1,
              child: Container(
                width: size * 0.3,
                height: size * 0.3,
                decoration: BoxDecoration(
                  color: status,
                  shape: BoxShape.circle,
                  border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class HumanAvatar extends StatelessWidget {
  const HumanAvatar({super.key, this.size = 32});
  final double size;
  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: size / 2,
    backgroundColor: Theme.of(context).colorScheme.primary,
    child: Icon(Icons.person_outline_rounded, size: size * 0.6, color: Colors.white),
  );
}

class Badge2 extends StatelessWidget {
  const Badge2(this.text, {super.key, this.color = Palette.grey, this.tooltip, this.onTap});
  final String text;
  final Color color;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    Widget w = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 11.5, color: _readable(context, color), fontWeight: FontWeight.w500),
      ),
    );
    if (onTap != null) w = HoverInk(onTap: onTap, borderRadius: BorderRadius.circular(20), child: w);
    if (tooltip != null) w = Tooltip(message: tooltip!, child: w);
    return w;
  }

  static Color _readable(BuildContext c, Color color) =>
      Theme.of(c).brightness == Brightness.dark ? Color.lerp(color, Colors.white, 0.45)! : color;
}

Widget taskBadge(String state) => Badge2(taskLabel(state), color: Palette.task(state), tooltip: 'task_state: $state');

Widget connBadge(String status) =>
    status == 'connected' ? Badge2(tr('online'), color: Palette.green) : Badge2(tr('offline'), color: Palette.grey);

class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 8});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// The house ornament: a small gold diamond, optionally between two hairline rules.
class Ornament extends StatelessWidget {
  const Ornament({super.key, this.size = 5, this.color, this.rules = 0});
  final double size;
  final Color? color;
  final double rules;
  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.accent(context);
    final d = Transform.rotate(angle: 0.7854, child: Container(width: size, height: size, color: c));
    if (rules <= 0) return SizedBox(width: size * 1.5, height: size * 1.5, child: Center(child: d));
    final line = Container(width: rules, height: 0.8, color: c.withValues(alpha: 0.7));
    return Row(mainAxisSize: MainAxisSize.min, children: [line, const SizedBox(width: 7), d, const SizedBox(width: 7), line]);
  }
}

/// The house press: no ripple. A soft gold wash on hover, a deeper one and a slight sink on
/// press, a hand cursor. For clickable areas that are not buttons (top-bar items, cards, rows).
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.padding = EdgeInsets.zero, this.radius = AppRadius.button, this.selected = false, this.tooltip});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final double radius;
  final bool selected;
  final String? tooltip;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _hover = false, _down = false;
  @override
  Widget build(BuildContext context) {
    final gold = AppColors.accent(context);
    final on = widget.onTap != null;
    final wash = !on
        ? Colors.transparent
        : _down
        ? gold.withValues(alpha: 0.20)
        : _hover || widget.selected
        ? gold.withValues(alpha: 0.10)
        : Colors.transparent;
    Widget w = MouseRegion(
      cursor: on ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = _down = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: on ? (_) => setState(() => _down = false) : null,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            padding: widget.padding,
            decoration: BoxDecoration(
              color: wash,
              borderRadius: BorderRadius.circular(widget.radius),
              border: Border.all(color: _hover && on ? gold.withValues(alpha: 0.35) : Colors.transparent, width: 0.8),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
    if (widget.tooltip != null) w = Tooltip(message: widget.tooltip!, child: w);
    return w;
  }
}

/// An InkWell whose hover and press always show: it brings its own (transparent) Material, so a
/// coloured box between it and the page's Material cannot hide the highlight.
class HoverInk extends StatelessWidget {
  const HoverInk({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.borderRadius,
    this.customBorder,
    this.hoverColor,
    this.highlightColor,
    this.mouseCursor,
  });
  final Widget child;
  final VoidCallback? onTap, onDoubleTap, onLongPress, onSecondaryTap;
  final BorderRadius? borderRadius;
  final ShapeBorder? customBorder;
  final Color? hoverColor, highlightColor;
  final MouseCursor? mouseCursor;
  @override
  Widget build(BuildContext context) {
    final gold = AppColors.accent(context);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        onDoubleTap: onDoubleTap,
        onLongPress: onLongPress,
        onSecondaryTap: onSecondaryTap,
        borderRadius: borderRadius ?? (customBorder == null ? BorderRadius.circular(AppRadius.button) : null),
        customBorder: customBorder,
        splashFactory: NoSplash.splashFactory,
        hoverColor: hoverColor ?? gold.withValues(alpha: 0.10),
        highlightColor: highlightColor ?? gold.withValues(alpha: 0.18),
        mouseCursor: mouseCursor ?? (onTap != null ? SystemMouseCursors.click : null),
        child: child,
      ),
    );
  }
}

/// A keyboard shortcut as this platform writes it: ⌘J on a Mac, Ctrl+J elsewhere.
String shortcutLabel(String key) =>
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.iOS) ? '⌘$key' : 'Ctrl+$key';

class UsageBar extends StatelessWidget {
  const UsageBar(this.percent, {super.key});
  final double percent;
  @override
  Widget build(BuildContext context) {
    final v = percent.clamp(0, 100).toDouble();
    final color = v >= 95
        ? Palette.red
        : v >= 80
        ? Palette.yellow
        : AppColors.accent(context);
    return Tooltip(
      message: '${v.round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(
          value: v / 100,
          minHeight: 4,
          color: color,
          backgroundColor: Theme.of(context).dividerColor.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

class CardBox extends StatelessWidget {
  const CardBox({super.key, this.title, this.trailing, required this.child, this.padding = const EdgeInsets.all(14)});
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: theme.dividerColor)),
              ),
              child: Row(
                children: [
                  Ornament(size: 5, color: AppColors.accent(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title!,
                      style: AppFonts.title.copyWith(fontSize: 13.5, letterSpacing: 1, color: theme.colorScheme.onSurface),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key, this.action});
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Ornament(size: 5, color: AppColors.accent(context), rules: 22),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).hintColor, letterSpacing: 0.6, height: 1.6),
          ),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    ),
  );
}

// --- Rich text: markdown with file references that open in the preview ---

const _fileExts =
    'md|markdown|mdx|txt|rst|pdf|docx?|odt|rtf|xlsx?|ods|pptx?|odp|csv|tsv|json|jsonl|ya?ml|toml|ini|cfg|conf|xml|html?|css|scss|less|js|mjs|cjs|jsx|ts|tsx|vue|svelte|py|ipynb|r|rmd|qmd|jl|rb|go|rs|java|kt|swift|c|h|cc|cpp|hpp|cs|php|sh|bash|zsh|ps1|sql|lua|dart|scala|tex|bib|log|png|jpe?g|gif|webp|svg|bmp|avif|tiff?|mp3|wav|ogg|m4a|flac|mp4|webm|mov|zip|gz|tgz|tar|lock|env|fa|fasta|fastq|gff|gtf|bed|vcf|sam|rds|parquet';
final _fileRe = RegExp(
  r'(?<![\p{L}\p{N}_/.@\-])((?:~/|\.{1,2}/|/)?(?:[\p{L}\p{N}_@.\-]+/)*[\p{L}\p{N}_@\-][\p{L}\p{N}_@.\-]*\.(?:' +
      _fileExts +
      r'))(?::(\d+))?(?![\p{L}\p{N}_/\-])',
  unicode: true,
  caseSensitive: false,
);
final _protectRe = RegExp(r'```[\s\S]*?```|`[^`\n]*`|!?\[[^\]\n]*\]\([^)\s]+\)|https?://\S+', unicode: true);

/// Turn bare file names into `mafile:` links, leaving code, links and URLs alone.
String linkFiles(String text) {
  final out = StringBuffer();
  var last = 0;
  void plain(String s) => out.write(
    s.replaceAllMapped(_fileRe, (m) {
      final line = m[2] != null ? '#L${m[2]}' : '';
      return '[${m[0]}](mafile:${Uri.encodeComponent(m[1]!)}$line)';
    }),
  );
  for (final m in _protectRe.allMatches(text)) {
    plain(text.substring(last, m.start));
    out.write(m[0]);
    last = m.end;
  }
  plain(text.substring(last));
  return out.toString();
}

Future<void> openFileRef(AppController app, String ref, [int? line]) async {
  final sid = app.sid;
  if (sid == null || app.api == null) return;
  try {
    final r = await app.api!.get('/api/fs/resolve', {'session_id': sid, 'path': ref});
    app.openPreview((r as Map)['path'] as String, line);
  } catch (e) {
    app.toast(tr('$e'), ToastKind.warn);
  }
}

class RichMd extends StatelessWidget {
  const RichMd(this.text, {super.key, required this.app, this.selectable = true, this.fontSize = 13.5});
  final String text;
  final AppController app;
  final bool selectable;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyMedium!.copyWith(fontSize: fontSize, height: 1.45);
    final mono = TextStyle(fontFamily: 'Menlo', fontFamilyFallback: const ['monospace'], fontSize: fontSize - 1);
    return MarkdownBody(
      data: linkFiles(text),
      selectable: selectable,
      softLineBreak: true,
      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
        p: base,
        listBullet: base,
        code: mono.copyWith(backgroundColor: theme.colorScheme.surfaceContainerHighest),
        codeblockDecoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(6)),
        a: TextStyle(color: theme.colorScheme.primary),
        blockquoteDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: theme.dividerColor, width: 3)),
        ),
      ),
      onTapLink: (text, href, title) async {
        if (href == null) return;
        if (href.startsWith('mafile:')) {
          final rest = href.substring(7);
          final hash = rest.indexOf('#L');
          final path = Uri.decodeComponent(hash >= 0 ? rest.substring(0, hash) : rest);
          final line = hash >= 0 ? int.tryParse(rest.substring(hash + 2)) : null;
          await openFileRef(app, path, line);
        } else {
          final u = Uri.tryParse(href);
          if (u != null && (u.scheme == 'http' || u.scheme == 'https')) {
            await launchUrl(u, mode: LaunchMode.externalApplication);
          }
        }
      },
    );
  }
}

/// Pre-formatted, selectable monospace text.
class Mono extends StatelessWidget {
  const Mono(this.text, {super.key, this.color, this.maxLines});
  final String text;
  final Color? color;
  final int? maxLines;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(6)),
    child: SelectableText(
      text,
      maxLines: maxLines,
      style: TextStyle(fontFamily: 'Menlo', fontFamilyFallback: const ['monospace'], fontSize: 12, color: color, height: 1.35),
    ),
  );
}

Future<void> copyText(AppController app, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  app.toast(tr('Copied'), ToastKind.ok);
}

/// A dropdown field that keeps working when its value disappears from the options.
/// Opens pncs_app's dropdown menu ([GlassDropdownButton]), never Flutter's DropdownButton.
class Pick<T> extends StatelessWidget {
  const Pick({super.key, required this.value, required this.items, required this.onChanged, this.dense = true, this.hint, this.dividerBefore = const {}, this.buttonLabel});
  final T? value;
  final List<(T, String)> items;
  final ValueChanged<T?>? onChanged;
  final bool dense;
  final String? hint;
  /// Items that start a new group (a divider above them)
  final Set<T> dividerBefore;
  /// What the closed button shows for the selected item (default: its menu label)
  final String Function(T value)? buttonLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = items.where((i) => i.$1 == value).firstOrNull;
    final enabled = onChanged != null;
    final text = current == null ? (hint ?? '') : (buttonLabel?.call(current.$1) ?? current.$2);
    return GlassDropdownButton<T>(
      enabled: enabled,
      matchButtonWidth: true,
      selectedValue: current?.$1,
      items: [for (final i in items) GlassDropdownItem(value: i.$1, label: i.$2, dividerBefore: dividerBefore.contains(i.$1))],
      onSelected: (v) => onChanged?.call(v),
      customButton: Padding(
        padding: EdgeInsets.symmetric(vertical: dense ? 2 : 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13,
                  color: current == null ? theme.hintColor : null,
                ),
              ),
            ),
            Icon(Icons.expand_more_rounded, size: 18, color: enabled ? AppColors.primary(context) : theme.disabledColor),
          ],
        ),
      ),
    );
  }
}

Widget boxed(BuildContext context, Widget child) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
  decoration: BoxDecoration(
    border: Border.all(color: Theme.of(context).dividerColor),
    borderRadius: BorderRadius.circular(AppRadius.input),
  ),
  child: child,
);

ApiClient? apiOf(AppController app) => app.api;
