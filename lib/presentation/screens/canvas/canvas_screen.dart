import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../domain/tools/canvas_tool.dart';

/// Interactive Canvas / Live Artifact Studio —
/// WebView-এ আসল HTML/CSS/JS প্রিভিউ, Code মোড, ভার্সন হিস্ট্রি,
/// ভিউপোর্ট টগল, কনসোল এরর ক্যাপচার, এক্সপোর্ট ও "Ask AI to edit"।
class CanvasScreen extends StatefulWidget {
  const CanvasScreen({
    super.key,
    required this.artifactId,
    required this.title,
    required this.baseDir,
    this.initialHtml,
    required this.onEditRequest,
  });

  final String artifactId;
  final String title;
  final String baseDir;

  /// টুল রান থেকে সরাসরি খোলার সময় প্রথম HTML (ভার্সন সেভ হওয়ার আগে)।
  final String? initialHtml;

  /// "Ask AI to edit" — চ্যাটে এডিট রিকোয়েস্ট পাঠায়।
  final void Function(String message) onEditRequest;

  static void open(
    BuildContext context, {
    required String artifactId,
    required String title,
    required String html,
    required String baseDir,
    required void Function(String message) onEditRequest,
  }) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CanvasScreen(
        artifactId: artifactId,
        title: title,
        baseDir: baseDir,
        initialHtml: html,
        onEditRequest: onEditRequest,
      ),
    ));
  }

  @override
  State<CanvasScreen> createState() => _CanvasScreenState();
}

class _CanvasScreenState extends State<CanvasScreen> {
  late final CanvasStore _store;
  WebViewController? _controller;
  final _console = <String>[];
  bool _codeMode = false;
  bool _desktopViewport = false;
  CanvasVersion? _current;
  List<CanvasVersion> _versions = const [];
  String _html = '';
  final _editController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _store = CanvasStore(baseDir: widget.baseDir);
    _loadArtifact();
  }

  void _loadArtifact() {
    final existing = _store.versions(widget.artifactId);
    if (existing.isEmpty && widget.initialHtml != null) {
      // প্রথমবার — টুল থেকে আসা কনটেন্ট v1 হিসেবে সেভ করি।
      _current = _store.saveVersion(
        id: widget.artifactId,
        title: widget.title,
        html: widget.initialHtml!,
      );
    } else {
      _current = existing.isEmpty ? null : existing.last;
    }
    _versions = _store.versions(widget.artifactId);
    _html = _current == null ? '' : (_store.readHtml(_current!) ?? '');
    _initWebView();
    if (mounted) setState(() {});
  }

  void _initWebView() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..setNavigationDelegate(NavigationDelegate(
        onWebResourceError: (e) {
          _addConsole('ResourceError: ${e.description}');
        },
      ))
      ..setOnConsoleMessage((msg) {
        if (msg.level == JavaScriptLogLevel.error ||
            msg.level == JavaScriptLogLevel.warning) {
          _addConsole('${msg.level.name}: ${msg.message}');
        }
      })
      ..loadHtmlString(_wrapForConsole(_html));
  }

  /// কনসোল ক্যাপচারের জন্য ছোট bootstrap ইনজেক্ট করা।
  String _wrapForConsole(String html) {
    if (html.isEmpty) {
      return '<!doctype html><html><body style="font-family:sans-serif;'
          'display:flex;align-items:center;justify-content:center;height:100vh;'
          'color:#888">Empty artifact</body></html>';
    }
    const bootstrap = '<script>'
        '(function(){var e=console.error,w=console.warn;'
        'console.error=function(){e.apply(console,arguments);'
        'if(window.flutter_inappwebview){}};})();</script>';
    if (html.contains('<head>')) {
      return html.replaceFirst('<head>', '<head>$bootstrap');
    }
    return '$bootstrap$html';
  }

  void _addConsole(String line) {
    if (!mounted) return;
    setState(() => _console.add(line));
  }

  Future<void> _switchVersion(CanvasVersion v) async {
    final html = _store.readHtml(v);
    if (html == null) return;
    setState(() {
      _current = v;
      _html = html;
      _console.clear();
    });
    await _controller?.loadHtmlString(_wrapForConsole(html));
  }

  Future<void> _reloadPreview() async {
    await _controller?.loadHtmlString(_wrapForConsole(_html));
    if (mounted) setState(() => _console.clear());
  }

  // ---------- Export ----------

  File _exportPath(String ext) {
    final dir = Directory('${widget.baseDir}/.seekhunter/exports')
      ..createSync(recursive: true);
    final safe = widget.title.replaceAll(RegExp(r'[^\w\u0980-\u09FF -]'), '').trim();
    return File('${dir.path}/${safe.isEmpty ? widget.artifactId : safe}_v${_current?.version ?? 1}.$ext');
  }

  Future<void> _exportHtml() async {
    final f = _exportPath('html')..writeAsStringSync(_html);
    await _share(f, 'HTML exported');
  }

  Future<void> _exportMarkdown() async {
    final f = _exportPath('md')
      ..writeAsStringSync('# ${widget.title}\n\n```html\n$_html\n```\n');
    await _share(f, 'Markdown exported');
  }

  Future<void> _exportPdf() async {
    final f = _exportPath('pdf');
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      build: (context) => [
        pw.Text(widget.title,
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 8),
        pw.Text('Artifact ${widget.artifactId} — version v${_current?.version ?? 1}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
        pw.SizedBox(height: 12),
        pw.Text(
          _html,
          style: const pw.TextStyle(fontSize: 7),
        ),
      ],
    ));
    await f.writeAsBytes(await doc.save());
    await _share(f, 'PDF exported');
  }

  Future<void> _exportSvg() async {
    final svgMatch = RegExp(r'<svg[\s\S]*?</svg>', caseSensitive: false)
        .firstMatch(_html);
    if (svgMatch == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No <svg> found in this artifact')),
      );
      return;
    }
    final f = _exportPath('svg')..writeAsStringSync(svgMatch.group(0)!);
    await _share(f, 'SVG exported');
  }

  Future<void> _share(File f, String msg) async {
    try {
      await Share.shareXFiles([XFile(f.path)], text: widget.title);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {}
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Export',
            icon: const Icon(Icons.ios_share),
            onSelected: (v) {
              switch (v) {
                case 'html':
                  _exportHtml();
                case 'md':
                  _exportMarkdown();
                case 'pdf':
                  _exportPdf();
                case 'svg':
                  _exportSvg();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'html', child: Text('Export as .html')),
              PopupMenuItem(value: 'md', child: Text('Export as .md')),
              PopupMenuItem(value: 'pdf', child: Text('Export as .pdf')),
              PopupMenuItem(value: 'svg', child: Text('Export <svg> as .svg')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Mode + viewport switcher
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                        value: false,
                        icon: Icon(Icons.play_arrow, size: 16),
                        label: Text('Preview')),
                    ButtonSegment(
                        value: true,
                        icon: Icon(Icons.code, size: 16),
                        label: Text('Code')),
                  ],
                  selected: {_codeMode},
                  onSelectionChanged: (s) =>
                      setState(() => _codeMode = s.first),
                  showSelectedIcon: false,
                ),
                const Spacer(),
                IconButton(
                  tooltip: _desktopViewport
                      ? 'Mobile viewport'
                      : 'Desktop viewport',
                  icon: Icon(_desktopViewport
                      ? Icons.smartphone
                      : Icons.desktop_windows_outlined),
                  onPressed: () =>
                      setState(() => _desktopViewport = !_desktopViewport),
                ),
                IconButton(
                  tooltip: 'Reload preview',
                  icon: const Icon(Icons.refresh),
                  onPressed: _reloadPreview,
                ),
              ],
            ),
          ),
          // Version history strip
          if (_versions.length > 1)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final v in _versions.reversed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('v${v.version}'),
                        selected: _current?.version == v.version,
                        onSelected: (_) => _switchVersion(v),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(child: _codeMode ? _buildCode(theme) : _buildPreview()),
          if (_console.isNotEmpty) _buildConsole(theme),
          _buildEditBar(theme),
        ],
      ),
    );
  }

  Widget _buildPreview() {
    final webview = WebViewWidget(controller: _controller!);
    if (!_desktopViewport) return webview;
    return Center(
      child: Container(
        width: 1024,
        margin: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        clipBehavior: Clip.antiAlias,
        child: webview,
      ),
    );
  }

  Widget _buildCode(ThemeData theme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: SelectableText(
        _html,
        style: theme.textTheme.bodySmall?.copyWith(
          fontFamily: 'monospace',
          height: 1.4,
        ),
      ),
    );
  }

  Widget _buildConsole(ThemeData theme) {
    return Container(
      constraints: const BoxConstraints(maxHeight: 90),
      width: double.infinity,
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in _console.take(6))
              Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: line.startsWith('error') || line.startsWith('ResourceError')
                      ? Colors.redAccent
                      : AppColors.textSecondaryDark,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditBar(ThemeData theme) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _editController,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Ask AI to edit this…',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: AppColors.accentBlue,
              child: IconButton(
                icon: const Icon(Icons.send, size: 18, color: Colors.white),
                onPressed: () {
                  final text = _editController.text.trim();
                  if (text.isEmpty) return;
                  _editController.clear();
                  FocusScope.of(context).unfocus();
                  HapticFeedback.selectionClick();
                  // কোড এডিটরে হাতে লেখা পরিবর্তন থাকলে আগে সেভ।
                  widget.onEditRequest(
                    'Edit canvas artifact ${widget.artifactId} '
                    '("${widget.title}"): $text — save a new version with '
                    'the canvas tool when done.',
                  );
                  Navigator.of(context).pop();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _editController.dispose();
    super.dispose();
  }
}
