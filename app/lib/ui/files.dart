import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/controller.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import 'changes.dart';
import 'refs.dart';
import 'widgets.dart';

// --- Explorer ---

class Explorer extends StatefulWidget {
  const Explorer({super.key, required this.app});
  final AppController app;
  @override
  State<Explorer> createState() => ExplorerState();
}

class ExplorerState extends State<Explorer> {
  final _children = <String, List<FsEntry>>{};
  final _expanded = <String>{};
  final _loading = <String>{};
  String? _error;
  String? _sid;
  int _version = -1;

  AppController get app => widget.app;

  Future<void> _load(String rel) async {
    final sid = app.sid;
    if (sid == null || app.api == null) return;
    setState(() => _loading.add(rel));
    try {
      final r = await app.api!.get('/api/fs/list', {'session_id': sid, 'path': rel});
      if (sid != app.sid || !mounted) return;
      setState(() {
        _children[rel] = [for (final e in ((r as Map)['entries'] as List)) FsEntry((e as Map).cast())];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading.remove(rel));
    }
  }

  Future<void> refresh() async {
    final open = {'', ..._expanded};
    _children.clear();
    for (final p in open) {
      await _load(p);
    }
  }

  void collapseAll() => setState(_expanded.clear);

  @override
  Widget build(BuildContext context) {
    if (_sid != app.sid || _version != app.explorerVersion) {
      _sid = app.sid;
      _version = app.explorerVersion;
      _children.clear();
      _expanded.clear();
      _error = null;
      if (_sid != null) WidgetsBinding.instance.addPostFrameCallback((_) => _load(''));
    }
    if (_sid == null) return EmptyNote(tr('No session selected'));
    if (_error != null && _children[''] == null) return EmptyNote(tr(_error));
    final rows = <Widget>[];
    void walk(String rel, int depth) {
      for (final e in _children[rel] ?? const <FsEntry>[]) {
        final open = _expanded.contains(e.path);
        rows.add(
          _TreeRow(
            entry: e,
            depth: depth,
            open: open,
            selected: app.previewPath == e.path,
            loading: _loading.contains(e.path),
            onTap: () {
              if (e.isDir) {
                setState(() => open ? _expanded.remove(e.path) : _expanded.add(e.path));
                if (!open && _children[e.path] == null) _load(e.path);
              } else {
                app.openPreview(e.path);
              }
            },
          ),
        );
        if (e.isDir && open) walk(e.path, depth + 1);
      }
    }

    walk('', 0);
    if (rows.isEmpty) {
      return _loading.contains('') ? const Center(child: CircularProgressIndicator(strokeWidth: 2)) : EmptyNote(tr('Empty folder'));
    }
    return ListView(padding: const EdgeInsets.only(bottom: 12), children: rows);
  }
}

IconData fileIcon(String name, bool isDir, bool open) {
  if (isDir) return open ? Icons.folder_open_outlined : Icons.folder_outlined;
  final ext = extOf(name);
  if (_imageExt.contains(ext) || const {'svg', 'tif', 'tiff', 'heic', 'heif', 'avif', 'psd', 'eps', 'ai', 'jp2', 'dng', 'cr2', 'nef', 'icns'}.contains(ext)) {
    return Icons.image_outlined;
  }
  if (ext == 'pdf') return Icons.picture_as_pdf_outlined;
  if (const {'md', 'markdown', 'txt', 'rst', 'docx', 'doc', 'rtf', 'odt', 'pages', 'tex'}.contains(ext)) return Icons.description_outlined;
  if (const {'csv', 'tsv', 'xlsx', 'xlsm', 'xls', 'ods', 'numbers', 'parquet'}.contains(ext)) return Icons.table_chart_outlined;
  if (const {'pptx', 'ppt', 'key', 'odp'}.contains(ext)) return Icons.slideshow_outlined;
  if (_videoExt.contains(ext)) return Icons.movie_outlined;
  if (_audioExt.contains(ext)) return Icons.music_note_outlined;
  if (const {'zip', 'jar', 'tar', 'tgz', 'gz', 'bz2', 'xz', '7z', 'rar'}.contains(ext)) return Icons.folder_zip_outlined;
  if (ext == 'ipynb') return Icons.auto_stories_outlined;
  if (const {'r', 'rmd', 'qmd', 'py', 'js', 'ts', 'tsx', 'dart', 'sh', 'go', 'rs', 'java', 'c', 'cpp', 'swift', 'sql', 'jl'}.contains(ext)) return Icons.code_rounded;
  if (const {'json', 'jsonl', 'yaml', 'yml', 'toml', 'ini', 'cfg', 'conf', 'xml', 'env', 'lock'}.contains(ext)) return Icons.data_object_rounded;
  return Icons.insert_drive_file_outlined;
}

class _TreeRow extends StatelessWidget {
  const _TreeRow({
    required this.entry,
    required this.depth,
    required this.open,
    required this.selected,
    required this.loading,
    required this.onTap,
  });
  final FsEntry entry;
  final int depth;
  final bool open, selected, loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return HoverInk(
      onTap: onTap,
      child: Container(
        color: selected ? theme.colorScheme.primary.withValues(alpha: 0.12) : null,
        padding: EdgeInsets.only(left: 8.0 + depth * 14, right: 8, top: 3, bottom: 3),
        child: Row(
          children: [
            SizedBox(
              width: 14,
              child: entry.isDir ? Icon(open ? Icons.expand_more_rounded : Icons.chevron_right_rounded, size: 14, color: theme.hintColor) : null,
            ),
            Icon(fileIcon(entry.name, entry.isDir, open), size: 16, color: entry.isDir ? AppColors.accent(context) : theme.hintColor),
            const SizedBox(width: 6),
            Expanded(
              child: Text(entry.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
            ),
            if (loading) const SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1.5)),
          ],
        ),
      ),
    );
  }
}

// --- Preview ---

/// Images Flutter decodes itself (a failed decode falls back to the server's PNG)
/// Save a project file where the person chooses, without a browser (the web build downloads it).
Future<void> saveFileAs(AppController app, Uri url, String name) async {
  if (kIsWeb) {
    await launchUrl(url, mode: LaunchMode.externalApplication);
    return;
  }
  final loc = await getSaveLocation(suggestedName: name);
  if (loc == null) return;
  try {
    final res = await http.get(url);
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    await File(loc.path).writeAsBytes(res.bodyBytes, flush: true);
    app.toast(
      tr('Saved to {path}', {'path': loc.path}),
      ToastKind.ok,
      Platform.isMacOS || Platform.isWindows ? tr('Show in folder') : null,
      () => Platform.isMacOS ? Process.run('open', ['-R', loc.path]) : Process.run('explorer', ['/select,', loc.path]),
    );
  } catch (e) {
    app.toast(tr('Could not save: {e}', {'e': '$e'}), ToastKind.error);
  }
}

const _imageExt = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'ico', 'wbmp'};

/// Images and document pages the server converts to PNG (sips / ImageMagick / Quick Look)
const _convertExt = {
  'tif', 'tiff', 'heic', 'heif', 'avif', 'psd', 'psb', 'eps', 'ps', 'ai', 'jp2', 'j2k', 'jpf', 'jpx', 'tga', 'exr', 'hdr',
  'dng', 'cr2', 'cr3', 'nef', 'arw', 'raf', 'orf', 'rw2', 'pict', 'pct', 'icns', 'xcf', 'emf', 'wmf', 'svgz',
  'key', 'pages', 'numbers', 'xls', 'ppt', 'pps', 'sketch', 'odp', 'odg', 'epub', 'vsdx',
};

/// Documents and containers the server renders as HTML
const _htmlExt = {
  'doc', 'rtf', 'rtfd', 'odt', 'wordml', 'webarchive', 'xlsx', 'xlsm', 'ods', 'pptx', 'ipynb',
  'zip', 'jar', 'tar', 'tgz', 'gz', 'bz2', 'xz', 'tbz2', 'txz',
};

const _videoExt = {'mp4', 'm4v', 'mov', 'webm'};
const _audioExt = {'mp3', 'wav', 'm4a', 'aac', 'flac', 'ogg', 'oga', 'opus'};

/// Files that never have a text diff: the Changes tab shows them as the explorer does
bool isBinaryExt(String ext) =>
    _imageExt.contains(ext) ||
    _convertExt.contains(ext) ||
    _htmlExt.contains(ext) ||
    _videoExt.contains(ext) ||
    _audioExt.contains(ext) ||
    const {'pdf', 'docx', 'pptx', 'xlsx', 'rds', 'rdata', 'parquet', 'h5', 'h5ad', 'feather', 'sqlite', 'db', 'bam', 'so', 'dylib', 'exe', 'dll', 'woff', 'woff2', 'ttf', 'otf', '7z', 'rar', 'dmg', 'iso', 'class', 'pyc', 'o', 'a'}.contains(ext);

/// Text that is really bytes (NULs or many undecodable characters near the start)
bool looksBinary(String text) {
  final head = text.length > 4000 ? text.substring(0, 4000) : text;
  if (head.isEmpty) return false;
  var bad = 0;
  for (final c in head.codeUnits) {
    if (c == 0 || c == 0xFFFD || (c < 9) || (c > 13 && c < 32 && c != 27)) bad++;
  }
  return bad > head.length * 0.02;
}
const _webExt = {'html', 'htm', 'svg', 'pdf', 'docx'};
const _textExt = {
  'txt',
  'log',
  'json',
  'jsonl',
  'yaml',
  'yml',
  'toml',
  'ini',
  'cfg',
  'conf',
  'xml',
  'css',
  'scss',
  'less',
  'js',
  'mjs',
  'cjs',
  'jsx',
  'ts',
  'tsx',
  'vue',
  'svelte',
  'py',
  'r',
  'rmd',
  'qmd',
  'jl',
  'rb',
  'go',
  'rs',
  'java',
  'kt',
  'swift',
  'c',
  'h',
  'cc',
  'cpp',
  'hpp',
  'cs',
  'php',
  'sh',
  'bash',
  'zsh',
  'ps1',
  'sql',
  'lua',
  'dart',
  'scala',
  'tex',
  'bib',
  'env',
  'lock',
  'gitignore',
  'fa',
  'fasta',
  'gff',
  'gtf',
  'bed',
  'vcf',
  'sam',
  'ipynb',
  'rst',
  'mdx',
};

bool get _webViewSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android);

class PreviewPane extends StatefulWidget {
  const PreviewPane({super.key, required this.app});
  final AppController app;
  @override
  State<PreviewPane> createState() => _PreviewPaneState();
}

class _PreviewPaneState extends State<PreviewPane> {
  String? _path;
  /// The agent workspace the shown file is in (a binary file from the Changes tab of a workspace)
  int? _slot;
  int _reload = 0;
  Future<Object?>? _content;
  WebViewController? _web;

  AppController get app => widget.app;

  Uri _raw(String path, {bool download = false}) =>
      app.api!.fsUrl('raw', app.sid!, {'path': path, if (download) 'download': 1, if (_slot != null) 'slot_id': _slot});

  /// The server's PNG of the file (any image format, or a document's first page)
  Uri _png(String path) => app.api!.fsUrl('image', app.sid!, {'path': path, 'max': 2400, if (_slot != null) 'slot_id': _slot, '_': _reload});

  String _mediaPage(Uri src, bool video) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? '#111319' : '#f6f1e7';
    final tag = video
        ? '<video controls preload="metadata" src="$src" style="max-width:100%;max-height:92vh;border-radius:8px;box-shadow:0 8px 24px rgba(0,0,0,.18)"></video>'
        : '<audio controls preload="metadata" src="$src" style="width:min(520px,90vw)"></audio>';
    return '<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"></head>'
        '<body style="margin:0;height:100vh;display:flex;align-items:center;justify-content:center;background:$bg">$tag</body></html>';
  }

  void _open(String path) {
    _path = path;
    final ext = extOf(baseName(path));
    _web = null;
    if (_imageExt.contains(ext) || _convertExt.contains(ext)) {
      _content = Future.value(null);
    } else if ((_videoExt.contains(ext) || _audioExt.contains(ext)) && _webViewSupported) {
      final c = WebViewController()..setJavaScriptMode(JavaScriptMode.disabled);
      c.loadHtmlString(_mediaPage(_raw(path), _videoExt.contains(ext)), baseUrl: app.api!.base.toString());
      _web = c;
      _content = Future.value(null);
    } else if (_htmlExt.contains(ext) && _webViewSupported) {
      final c = WebViewController()..setJavaScriptMode(JavaScriptMode.disabled);
      _content = app.api!.get('/api/fs/html', {'session_id': app.sid, 'path': path, if (_slot != null) 'slot_id': _slot}).then((r) {
        c.loadHtmlString((r as Map)['html'] as String);
        return null;
      });
      _web = c;
    } else if (_webExt.contains(ext) && _webViewSupported) {
      final c = WebViewController()
        ..setJavaScriptMode(ext == 'html' || ext == 'htm' ? JavaScriptMode.unrestricted : JavaScriptMode.disabled);
      if (ext == 'docx') {
        _content = app.api!.get('/api/fs/docx', {'session_id': app.sid, 'path': path}).then((r) {
          c.loadHtmlString(
            '<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">'
            '<style>body{font:14px -apple-system,sans-serif;max-width:820px;margin:24px auto;padding:0 16px;line-height:1.55}'
            'table{border-collapse:collapse}td,th{border:1px solid #ccc;padding:4px 8px}</style></head>'
            '<body>${(r as Map)['html']}</body></html>',
          );
          return null;
        });
      } else {
        c.loadRequest(_raw(path));
        _content = Future.value(null);
      }
      _web = c;
    } else if (_webExt.contains(ext) || _htmlExt.contains(ext) || _videoExt.contains(ext) || _audioExt.contains(ext) || isBinaryExt(ext)) {
      _content = Future.value(null);
    } else {
      _content = app.api!.getText(_raw(path));
    }
  }

  @override
  Widget build(BuildContext context) {
    // A changed file from the Changes tab: its diff, in the same pane as file previews
    final diff = app.previewDiff;
    final changed = diff != null && app.sid != null ? ChangedFile(diff) : null;
    // A binary change (PDF, image…) has no text diff: show the file itself, as the explorer does
    // (by its kind too: git does not flag every new image or document as binary)
    final binaryChange = changed != null && (changed.binary || isBinaryExt(extOf(baseName(changed.path)))) && changed.status != 'deleted';
    if (changed != null && !binaryChange) {
      return DiffPane(key: ValueKey('diff:${changed.path}:${app.changesSlot ?? ''}'), app: app, file: changed, onClose: app.closeDiff);
    }
    final path = binaryChange ? changed.path : app.previewPath;
    final theme = Theme.of(context);
    if (path == null || app.sid == null) {
      _path = null;
      return EmptyNote(tr('Click a file in the explorer or a file name in the chat to preview it here.'));
    }
    final slot = binaryChange ? app.changesSlot : null;
    if (path != _path || slot != _slot) {
      _slot = slot;
      _open(path);
    }
    final name = baseName(path);
    final ext = extOf(name);

    Widget body;
    if (_imageExt.contains(ext) || _convertExt.contains(ext)) {
      Widget converted() => Image.network(
        _png(path).toString(),
        key: ValueKey('png:$path:$_reload'),
        filterQuality: FilterQuality.medium,
        loadingBuilder: (_, child, p) => p == null ? child : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        errorBuilder: (_, e, _) => _NoPreview(app: app, path: path, raw: _raw(path), download: _raw(path, download: true)),
      );
      body = _ImageStage(
        child: _convertExt.contains(ext)
            ? converted()
            : Image.network(
                '${_raw(path)}&_=$_reload',
                key: ValueKey('raw:$path:$_reload'),
                filterQuality: FilterQuality.medium,
                // A file Flutter cannot decode (16-bit, CMYK, an unusual profile…): the server converts it
                errorBuilder: (_, _, _) => converted(),
              ),
      );
    } else if (_web != null) {
      body = FutureBuilder(
        future: _content,
        builder: (_, snap) => snap.hasError ? EmptyNote(tr('${snap.error}')) : WebViewWidget(controller: _web!),
      );
    } else {
      body = FutureBuilder<Object?>(
        future: _content,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
          if (snap.hasError) return EmptyNote(tr('${snap.error}'));
          final text = snap.data;
          if (text is! String || looksBinary(text)) return _NoPreview(app: app, path: path, raw: _raw(path), download: _raw(path, download: true));
          if (ext == 'md' || ext == 'markdown' || ext == 'mdx') {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: RichMd(text, app: app),
            );
          }
          if (ext == 'csv' || ext == 'tsv') return _CsvView(text: text, sep: ext == 'tsv' ? '\t' : ',');
          if (_textExt.contains(ext) || text.length < 2000000) return _CodeView(text: text, line: app.previewLine);
          return _NoPreview(app: app, path: path, raw: _raw(path), download: _raw(path, download: true));
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              Icon(fileIcon(name, false, false), size: 16, color: theme.hintColor),
              const SizedBox(width: 6),
              Expanded(
                child: Tooltip(
                  message: path,
                  child: Text(path, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                ),
              ),
              IconButton(
                tooltip: tr('Reload'),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                onPressed: () => setState(() {
                  _reload++;
                  _open(path);
                }),
              ),
              if (const {'md', 'markdown', 'txt', 'docx', 'tex', 'rst'}.contains(ext))
                IconButton(
                  tooltip: tr('Check references'),
                  icon: const Icon(Icons.fact_check_outlined, size: 16),
                  onPressed: () => checkReferencesDialog(context, app, path: path),
                ),
              IconButton(
                tooltip: tr('Mention in chat'),
                icon: const Icon(Icons.alternate_email_rounded, size: 16),
                onPressed: () => app.mention(path),
              ),
              IconButton(
                tooltip: tr('Open in browser'),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                onPressed: () => launchUrl(_raw(path), mode: LaunchMode.externalApplication),
              ),
              IconButton(
                tooltip: tr('Download'),
                icon: const Icon(Icons.download_rounded, size: 16),
                onPressed: () => saveFileAs(app, _raw(path, download: true), name),
              ),
              IconButton(
                tooltip: tr('Close preview'),
                icon: const Icon(Icons.close_rounded, size: 16),
                onPressed: () {
                  if (binaryChange) {
                    app.closeDiff();
                  } else {
                    app.previewPath = null;
                    app.refresh();
                  }
                },
              ),
            ],
          ),
        ),
        if (binaryChange)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
            child: Text(
              tr('Binary file — no text diff. Showing the current version.'),
              style: TextStyle(fontSize: 12, color: theme.colorScheme.onSecondaryContainer),
            ),
          ),
        Expanded(child: body),
      ],
    );
  }
}

/// An image on a paper stage: fitted, zoomable to 10×, with a fine frame.
class _ImageStage extends StatelessWidget {
  const _ImageStage({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surfaceContainerLowest,
      child: InteractiveViewer(
        maxScale: 10,
        minScale: 0.5,
        boundaryMargin: const EdgeInsets.all(200),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: theme.dividerColor, width: 0.8),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 14, offset: const Offset(0, 4))],
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _NoPreview extends StatelessWidget {
  const _NoPreview({required this.app, required this.path, required this.raw, required this.download});
  final AppController app;
  final String path;
  final Uri raw, download;
  @override
  Widget build(BuildContext context) => EmptyNote(
    tr('No preview for this file type.'),
    action: Wrap(
      spacing: 8,
      children: [
        OutlinedButton(
          onPressed: () => launchUrl(raw, mode: LaunchMode.externalApplication),
          child: Text(tr('Open in browser')),
        ),
        OutlinedButton(
          onPressed: () => saveFileAs(app, download, baseName(path)),
          child: Text(tr('Download')),
        ),
      ],
    ),
  );
}

class _CodeView extends StatefulWidget {
  const _CodeView({required this.text, this.line});
  final String text;
  final int? line;
  @override
  State<_CodeView> createState() => _CodeViewState();
}

class _CodeViewState extends State<_CodeView> {
  final _scroll = ScrollController();
  static const _lineH = 18.0;

  @override
  void initState() {
    super.initState();
    if (widget.line != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(((widget.line! - 5) * _lineH).clamp(0, _scroll.position.maxScrollExtent));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lines = widget.text.split('\n');
    const style = TextStyle(fontFamily: 'Menlo', fontFamilyFallback: ['monospace'], fontSize: 12.5, height: _lineH / 12.5);
    final gutter = '${lines.length}'.length * 8.0 + 16;
    return SelectionArea(
      child: Scrollbar(
        controller: _scroll,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: 2400,
            child: ListView.builder(
              controller: _scroll,
              itemExtent: _lineH,
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: lines.length,
              itemBuilder: (_, i) => Container(
                color: widget.line == i + 1 ? Palette.yellow.withValues(alpha: 0.18) : null,
                child: Row(
                  children: [
                    SizedBox(
                      width: gutter,
                      child: SelectionContainer.disabled(
                        child: Text(
                          '${i + 1}',
                          textAlign: TextAlign.right,
                          style: style.copyWith(color: theme.hintColor),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(lines[i], style: style, softWrap: false),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

List<List<String>> parseCsv(String text, String sep) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == sep) {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = [];
      if (rows.length >= 2000) break;
    } else {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    rows.add(row);
  }
  return rows;
}

class _CsvView extends StatelessWidget {
  const _CsvView({required this.text, required this.sep});
  final String text, sep;
  @override
  Widget build(BuildContext context) {
    final rows = parseCsv(text, sep);
    if (rows.isEmpty) return EmptyNote(tr('Empty file'));
    final cols = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    List<String> pad(List<String> r) => [...r, for (var i = r.length; i < cols; i++) ''];
    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 34,
          dataRowMinHeight: 26,
          dataRowMaxHeight: 40,
          columns: [
            for (final h in pad(rows.first))
              DataColumn(
                label: Text(h, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
          ],
          rows: [
            for (final r in rows.skip(1)) DataRow(cells: [for (final c in pad(r).take(cols)) DataCell(SelectableText(c))]),
          ],
        ),
      ),
    );
  }
}
