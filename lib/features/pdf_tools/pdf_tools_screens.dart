import '../../core/human_error.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/pdf_ops_service.dart';

void _snack(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

bool _guardNative(BuildContext context) {
  if (PdfOpsService.isSupported) return true;
  _snack(context, 'This tool runs on your Android phone.');
  return false;
}

class _PdfList extends StatelessWidget {
  final List<DocumentModel> docs;
  final Set<String> selected;
  final ValueChanged<DocumentModel> onTap;
  const _PdfList({
    required this.docs,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (docs.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(30),
          child: Text(
            'No PDFs in your library yet.\nCreate or scan one first.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.mutedText),
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: docs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final doc = docs[i];
        final isSel = selected.contains(doc.path);
        return Container(
          decoration: BoxDecoration(
            color: AppTheme.pureWhite,
            border: Border.all(
              color: isSel ? AppTheme.gold : AppTheme.border,
              width: isSel ? 1.6 : 1,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: ListTile(
            leading: const Icon(
              Icons.picture_as_pdf_outlined,
              color: AppTheme.goldDark,
            ),
            title: Text(
              doc.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('${doc.formattedSize} • ${doc.formattedDate}'),
            trailing: isSel
                ? const Icon(Icons.check_circle, color: AppTheme.goldDark)
                : const Icon(Icons.circle_outlined, color: AppTheme.border),
            onTap: () => onTap(doc),
          ),
        );
      },
    );
  }
}

class _ToolScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? action;
  const _ToolScaffold({
    required this.title,
    required this.subtitle,
    required this.child,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(subtitle, style: const TextStyle(color: AppTheme.mutedText)),
            const SizedBox(height: 16),
            Expanded(child: child),
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
  }
}

List<DocumentModel> _pdfs(AppProvider app) =>
    app.documents.where((d) => !d.isWord).toList();

String _stamp() => DateTime.now().millisecondsSinceEpoch.toString();

// ---------------- Merge ----------------

class MergeScreen extends StatefulWidget {
  const MergeScreen({super.key});
  @override
  State<MergeScreen> createState() => _MergeScreenState();
}

class _MergeScreenState extends State<MergeScreen> {
  final List<String> _order = [];
  bool _busy = false;

  Future<void> _merge() async {
    if (_order.length < 2 || !_guardNative(context)) return;
    setState(() => _busy = true);
    final app = context.read<AppProvider>();
    try {
      final dir = await app.paperPilotDirPath();
      final out = '$dir/Merged_${_stamp()}.pdf';
      await PdfOpsService.merge(inputPaths: _order, outputPath: out);
      await app.registerProducedPdf(out, displayName: 'Merged_${_stamp()}.pdf');
      if (mounted) {
        _snack(context, 'Merged PDF saved to Files.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        _snack(
          context,
          humanError(
            e,
            fallback: 'Merge failed. One of the PDFs may be damaged.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return _ToolScaffold(
      title: 'Merge PDFs',
      subtitle:
          'Tap PDFs in the order you want them joined. '
          'Selected: ${_order.length}',
      action: FilledButton.icon(
        onPressed: (_order.length >= 2 && !_busy) ? _merge : null,
        icon: const Icon(Icons.merge_type_rounded, size: 18),
        label: Text(_busy ? 'Merging…' : 'Merge ${_order.length} PDFs'),
      ),
      child: _PdfList(
        docs: _pdfs(app),
        selected: _order.toSet(),
        onTap: (doc) => setState(() {
          _order.contains(doc.path)
              ? _order.remove(doc.path)
              : _order.add(doc.path);
        }),
      ),
    );
  }
}

// ---------------- Split ----------------

class SplitScreen extends StatefulWidget {
  const SplitScreen({super.key});
  @override
  State<SplitScreen> createState() => _SplitScreenState();
}

class _SplitScreenState extends State<SplitScreen> {
  DocumentModel? _selected;
  int? _pages;
  bool _busy = false;

  Future<void> _pick(DocumentModel doc) async {
    setState(() {
      _selected = doc;
      _pages = null;
    });
    if (!PdfOpsService.isSupported) return;
    try {
      final count = await PdfOpsService.pageCount(doc.path);
      if (mounted) setState(() => _pages = count);
    } catch (_) {
      if (mounted) setState(() => _pages = null);
    }
  }

  Future<void> _split() async {
    if (_selected == null || !_guardNative(context)) return;
    setState(() => _busy = true);
    final app = context.read<AppProvider>();
    try {
      final dir = await app.paperPilotDirPath();
      final base = _selected!.name.replaceAll('.pdf', '');
      final outputs = await PdfOpsService.split(
        path: _selected!.path,
        outDir: dir,
        prefix: base,
      );
      for (final path in outputs) {
        await app.registerProducedPdf(
          path,
          displayName: path.split('/').last,
          subjectId: _selected!.subjectId,
        );
      }
      if (mounted) {
        _snack(context, 'Split into ${outputs.length} PDFs — see Files.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        _snack(
          context,
          humanError(e, fallback: 'Split failed. This PDF may be damaged.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return _ToolScaffold(
      title: 'Split PDF',
      subtitle: _selected == null
          ? 'Pick a PDF to split into single-page PDFs.'
          : '${_selected!.name}'
                '${_pages == null ? '' : ' • $_pages pages'}',
      action: FilledButton.icon(
        onPressed: (_selected != null && !_busy) ? _split : null,
        icon: const Icon(Icons.content_cut_rounded, size: 18),
        label: Text(_busy ? 'Splitting…' : 'Split into pages'),
      ),
      child: _PdfList(
        docs: _pdfs(app),
        selected: {if (_selected != null) _selected!.path},
        onTap: _pick,
      ),
    );
  }
}

// ---------------- Compress ----------------

class CompressScreen extends StatefulWidget {
  const CompressScreen({super.key});
  @override
  State<CompressScreen> createState() => _CompressScreenState();
}

class _CompressScreenState extends State<CompressScreen> {
  DocumentModel? _selected;
  double _scale = 1.0;
  bool _busy = false;

  Future<void> _compress() async {
    if (_selected == null || !_guardNative(context)) return;
    setState(() => _busy = true);
    final app = context.read<AppProvider>();
    try {
      final dir = await app.paperPilotDirPath();
      final name = 'Compressed_${_stamp()}.pdf';
      final out = '$dir/$name';
      // Pipeline: render pages -> compress each page image with
      // flutter_image_compress -> rebuild the PDF from the smaller
      // images. Falls back to the native re-render if anything in
      // the pipeline fails.
      try {
        final quality = _scale >= 1.4
            ? 82
            : _scale >= 1.0
            ? 62
            : 42;
        final pages = await PdfOpsService.renderPages(
          inputPath: _selected!.path,
          outputDir: '$dir/compress_${_stamp()}',
        );
        if (pages.isEmpty) throw Exception('No pages rendered');
        final pdf = pw.Document();
        for (final pagePath in pages) {
          final compressed = await FlutterImageCompress.compressWithFile(
            pagePath,
            quality: quality,
            format: CompressFormat.jpeg,
          );
          final bytes = compressed ?? await File(pagePath).readAsBytes();
          final image = pw.MemoryImage(bytes);
          pdf.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              build: (context) =>
                  pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
            ),
          );
        }
        await File(out).writeAsBytes(await pdf.save());
      } catch (_) {
        await PdfOpsService.compress(
          path: _selected!.path,
          outputPath: out,
          scale: _scale,
        );
      }
      final doc = await app.registerProducedPdf(out, displayName: name);
      if (mounted) {
        _snack(
          context,
          'Done: ${_selected!.formattedSize} → ${doc.formattedSize}. '
          'Saved to Files.',
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        _snack(
          context,
          humanError(e, fallback: 'Compress failed. This PDF may be damaged.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return _ToolScaffold(
      title: 'Compress PDF',
      subtitle:
          'Best for scanned documents. Pages are re-rendered at a '
          'smaller size — text PDFs become image-based.',
      action: FilledButton.icon(
        onPressed: (_selected != null && !_busy) ? _compress : null,
        icon: const Icon(Icons.compress_rounded, size: 18),
        label: Text(_busy ? 'Compressing…' : 'Compress PDF'),
      ),
      child: Column(
        children: [
          SegmentedButton<double>(
            segments: const [
              ButtonSegment(value: 1.4, label: Text('Light')),
              ButtonSegment(value: 1.0, label: Text('Medium')),
              ButtonSegment(value: 0.7, label: Text('Strong')),
            ],
            selected: {_scale},
            onSelectionChanged: (s) => setState(() => _scale = s.first),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _PdfList(
              docs: _pdfs(app),
              selected: {if (_selected != null) _selected!.path},
              onTap: (doc) => setState(() => _selected = doc),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- Preview + Reorder ----------------

class PreviewScreen extends StatefulWidget {
  final bool reorder;
  const PreviewScreen({super.key, this.reorder = false});
  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  DocumentModel? _selected;
  List<String> _pages = [];
  List<int> _order = [];
  bool _loading = false;
  bool _busy = false;

  Future<void> _pick(DocumentModel doc) async {
    if (!_guardNative(context)) return;
    setState(() {
      _selected = doc;
      _loading = true;
      _pages = [];
      _order = [];
    });
    try {
      final app = context.read<AppProvider>();
      final dir = await app.paperPilotDirPath();
      final pages = await PdfOpsService.renderPages(
        inputPath: doc.path,
        outputDir: '$dir/preview_${_stamp()}',
      );
      if (mounted) {
        setState(() {
          _pages = pages;
          _order = List.generate(pages.length, (i) => i);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _snack(context, humanError(e, fallback: 'Could not render this PDF.'));
      }
    }
  }

  Future<void> _saveReorder() async {
    if (_selected == null) return;
    setState(() => _busy = true);
    final app = context.read<AppProvider>();
    try {
      final dir = await app.paperPilotDirPath();
      final name = 'Reordered_${_stamp()}.pdf';
      final out = '$dir/$name';
      await PdfOpsService.reorder(
        path: _selected!.path,
        outputPath: out,
        order: _order,
      );
      await app.registerProducedPdf(
        out,
        displayName: name,
        subjectId: _selected!.subjectId,
      );
      if (mounted) {
        _snack(context, 'Reordered PDF saved to Files.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        _snack(
          context,
          humanError(e, fallback: 'Reorder failed. This PDF may be damaged.'),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    if (_selected == null) {
      return _ToolScaffold(
        title: widget.reorder ? 'Reorder Pages' : 'PDF Preview',
        subtitle: widget.reorder
            ? 'Pick a PDF, drag its pages into a new order, save.'
            : 'Pick a PDF to see every page.',
        child: _PdfList(docs: _pdfs(app), selected: const {}, onTap: _pick),
      );
    }
    return _ToolScaffold(
      title: widget.reorder ? 'Reorder Pages' : 'PDF Preview',
      subtitle:
          '${_selected!.name} • ${_pages.length} pages'
          '${widget.reorder ? ' • drag to reorder' : ''}',
      action: widget.reorder
          ? FilledButton.icon(
              onPressed: _busy ? null : _saveReorder,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(_busy ? 'Saving…' : 'Save reordered PDF'),
            )
          : OutlinedButton(
              onPressed: () => setState(() {
                _selected = null;
                _pages = [];
              }),
              child: const Text('Choose another PDF'),
            ),
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _pages.isEmpty
          ? const Center(child: Text('No pages could be rendered.'))
          : widget.reorder
          ? ReorderableListView.builder(
              itemCount: _order.length,
              onReorderItem: (oldIndex, newIndex) => setState(() {
                final item = _order.removeAt(oldIndex);
                _order.insert(newIndex, item);
              }),
              itemBuilder: (context, i) {
                final pageIndex = _order[i];
                return ListTile(
                  key: ValueKey('page-$pageIndex'),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(_pages[pageIndex]),
                      width: 44,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
                  title: Text('Page ${pageIndex + 1}'),
                  subtitle: Text('Position ${i + 1}'),
                  trailing: const Icon(Icons.drag_handle_rounded),
                );
              },
            )
          : PageView.builder(
              itemCount: _pages.length,
              itemBuilder: (context, i) => Column(
                children: [
                  Expanded(
                    child: InteractiveViewer(
                      child: Image.file(File(_pages[i]), fit: BoxFit.contain),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      'Page ${i + 1} of ${_pages.length}',
                      style: const TextStyle(color: AppTheme.mutedText),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
