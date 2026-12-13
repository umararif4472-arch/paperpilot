import '../../core/human_error.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/ai_cam_service.dart';
import '../../services/docx_rich.dart';
import '../../services/file_readers.dart';
import '../../services/pdf_ops_service.dart';
import '../editor/docx_editor_screen.dart';
import '../editor/image_edit_screen.dart';
import '../editor/pdf_markup_screen.dart';
import '../editor/text_editor_screen.dart';
import '../editor/xlsx_edit_screen.dart';
import '../ocr/ocr_result_screen.dart';
import 'docx_page_view.dart';
import 'save_as_sheet.dart';

/// Universal opener (Phase A): routes a library document to its
/// in-app viewer. Everything here is view-only for now and says so
/// honestly — editing in the same format is a later phase.
Future<void> openDocumentViewer(BuildContext context, DocumentModel doc) async {
  if (!await File(doc.path).exists()) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('File not found.')));
    }
    return;
  }
  if (!context.mounted) return;
  final screen = switch (doc.extension) {
    'pdf' => PdfViewScreen(document: doc),
    'jpg' || 'jpeg' || 'png' || 'webp' => ImageViewScreen(document: doc),
    'docx' => DocxViewScreen(document: doc),
    'xlsx' => XlsxViewScreen(document: doc),
    'pptx' => PptxViewScreen(document: doc),
    'txt' || 'md' || 'csv' || 'json' => TextFileViewScreen(document: doc),
    _ => null,
  };
  if (screen == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          doc.extension == 'doc'
              ? 'Legacy .doc files are not supported yet — open it in '
                    'Word or WPS and save as .docx first.'
              : 'PaperPilot can\'t open .${doc.extension} yet.',
        ),
      ),
    );
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
}

class _ViewerScaffold extends StatelessWidget {
  final String title;
  final String typeLabel;
  final Widget child;

  /// Optional edit action (Phase B/C). When null the banner is the
  /// honest view-only notice.
  final VoidCallback? onEdit;
  final String? editLabel;

  /// When set, the banner gains a gold Save As / Export action.
  final DocumentModel? document;
  const _ViewerScaffold({
    required this.title,
    required this.typeLabel,
    required this.child,
    this.onEdit,
    this.editLabel,
    this.document,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: AppTheme.obsidian,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Icon(
                  Icons.visibility_outlined,
                  size: 14,
                  color: AppTheme.champagne,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    onEdit == null
                        ? '$typeLabel • View only'
                        : '$typeLabel • View — or tap Edit to change it',
                    style: const TextStyle(
                      color: AppTheme.champagne,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (document != null)
                  TextButton.icon(
                    onPressed: () => showSaveAsSheet(context, document!),
                    icon: const Icon(
                      Icons.save_as_outlined,
                      size: 15,
                      color: AppTheme.gold,
                    ),
                    label: const Text(
                      'Save as',
                      style: TextStyle(
                        color: AppTheme.gold,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                if (onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(
                      Icons.edit_outlined,
                      size: 15,
                      color: AppTheme.gold,
                    ),
                    label: Text(
                      editLabel ?? 'Edit',
                      style: const TextStyle(
                        color: AppTheme.gold,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _LoadingError extends StatelessWidget {
  final Object? error;
  const _LoadingError({this.error});

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            humanError(error!, fallback: 'Could not open this file.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.mutedText),
          ),
        ),
      );
    }
    return const Center(child: CircularProgressIndicator());
  }
}

/// PDF viewer: renders every page in-app.
class PdfViewScreen extends StatefulWidget {
  final DocumentModel document;
  const PdfViewScreen({super.key, required this.document});

  @override
  State<PdfViewScreen> createState() => _PdfViewScreenState();
}

class _PdfViewScreenState extends State<PdfViewScreen> {
  List<String> _pages = [];
  Object? _error;
  bool _loading = true;
  bool _extracting = false;

  /// Fetch text from the PDF: OCR every rendered page on-device
  /// and combine, with the engine honestly labelled.
  Future<void> _extractText() async {
    if (_extracting || _pages.isEmpty) return;
    setState(() => _extracting = true);
    try {
      final buffer = StringBuffer();
      String? engine;
      for (var i = 0; i < _pages.length; i++) {
        final outcome = await AiCamService.extractTextDetailed(_pages[i]);
        engine ??= outcome.engine;
        if (outcome.text.trim().isNotEmpty) {
          if (_pages.length > 1) buffer.writeln('— Page ${i + 1} —');
          buffer.writeln(outcome.text.trim());
          buffer.writeln();
        }
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OcrResultScreen(
            text: buffer.toString().trim(),
            error: buffer.isEmpty
                ? 'No readable text was found in this PDF. It may be '
                      'a scanned image with faint print.'
                : null,
            engine: engine,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              humanError(e, fallback: 'Could not extract text from this PDF.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final app = context.read<AppProvider>();
      final dir = await app.paperPilotDirPath();
      final pages = await PdfOpsService.renderPages(
        inputPath: widget.document.path,
        outputDir: '$dir/view_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) {
        setState(() {
          _pages = pages;
          _loading = false;
        });
      }
    } catch (e) {
      // Never surface a raw PlatformException to the user.
      debugPrint('PDF render failed: $e');
      if (mounted) {
        setState(() {
          _error = Exception(
            "Couldn't display this PDF page. The file may be "
            'damaged or in a format this viewer cannot render.',
          );
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ViewerScaffold(
      title: widget.document.name,
      document: widget.document,
      typeLabel: 'PDF',
      editLabel: 'Annotate',
      onEdit: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PdfMarkupScreen(document: widget.document),
        ),
      ),
      child: _loading || _error != null
          ? _LoadingError(error: _error)
          : Stack(
              children: [
                ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
                  itemCount: _pages.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, i) => ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(File(_pages[i])),
                  ),
                ),
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: FilledButton.icon(
                    onPressed: _extracting ? null : _extractText,
                    icon: _extracting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.text_fields_rounded, size: 18),
                    label: Text(_extracting ? 'Reading…' : 'Extract text'),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Image viewer with zoom + the existing OCR path.
class ImageViewScreen extends StatelessWidget {
  final DocumentModel document;
  const ImageViewScreen({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
    return _ViewerScaffold(
      title: document.name,
      document: document,
      typeLabel: 'Image',
      editLabel: 'Edit image',
      onEdit: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ImageEditScreen(document: document)),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 0.6,
              maxScale: 5,
              child: Center(child: Image.file(File(document.path))),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 16,
            child: FilledButton.icon(
              onPressed: () async {
                final outcome = await AiCamService.extractTextDetailed(
                  document.path,
                );
                if (context.mounted) {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => OcrResultScreen(
                        text: outcome.text,
                        error: outcome.error,
                        engine: outcome.engine,
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.text_fields_rounded, size: 18),
              label: const Text('Extract text'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Word .docx viewer: the document with its formatting — headings,
/// styled runs, lists, real tables and pictures (v1.8.0).
class DocxViewScreen extends StatelessWidget {
  final DocumentModel document;
  const DocxViewScreen({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
    return _ViewerScaffold(
      title: document.name,
      document: document,
      typeLabel: 'Word',
      onEdit: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => DocxEditorScreen(document: document)),
      ),
      child: FutureBuilder<RichDoc>(
        future: File(document.path).readAsBytes().then(parseDocxRich),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadingError(error: snapshot.error);
          }
          if (!snapshot.hasData) return const _LoadingError();
          return DocxPageView(doc: snapshot.data!);
        },
      ),
    );
  }
}

/// Excel .xlsx viewer: sheets as simple tables.
class XlsxViewScreen extends StatelessWidget {
  final DocumentModel document;
  const XlsxViewScreen({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
    return _ViewerScaffold(
      title: document.name,
      document: document,
      typeLabel: 'Excel',
      onEdit: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => XlsxEditScreen(document: document)),
      ),
      child: FutureBuilder<List<XlsxSheet>>(
        future: File(document.path).readAsBytes().then((b) => xlsxSheets(b)),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadingError(error: snapshot.error);
          }
          if (!snapshot.hasData) return const _LoadingError();
          final sheets = snapshot.data!;
          if (sheets.length == 1) return _SheetTable(sheet: sheets.first);
          return DefaultTabController(
            length: sheets.length,
            child: Column(
              children: [
                TabBar(
                  isScrollable: true,
                  labelColor: AppTheme.obsidian,
                  indicatorColor: AppTheme.gold,
                  tabs: [for (final s in sheets) Tab(text: s.name)],
                ),
                Expanded(
                  child: TabBarView(
                    children: [for (final s in sheets) _SheetTable(sheet: s)],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SheetTable extends StatelessWidget {
  final XlsxSheet sheet;
  const _SheetTable({required this.sheet});

  @override
  Widget build(BuildContext context) {
    if (sheet.rows.isEmpty) {
      return const Center(
        child: Text(
          'This sheet is empty.',
          style: TextStyle(color: AppTheme.mutedText),
        ),
      );
    }
    final columns = sheet.rows.fold<int>(
      0,
      (max, r) => r.length > max ? r.length : max,
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(color: AppTheme.border),
          children: [
            for (var r = 0; r < sheet.rows.length; r++)
              TableRow(
                decoration: BoxDecoration(
                  color: r == 0 ? AppTheme.chipBackground : AppTheme.pureWhite,
                ),
                children: [
                  for (var c = 0; c < columns; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Text(
                        c < sheet.rows[r].length ? sheet.rows[r][c] : '',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: r == 0
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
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

/// PowerPoint .pptx viewer: slide cards with text + first picture.
class PptxViewScreen extends StatelessWidget {
  final DocumentModel document;
  const PptxViewScreen({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
    return _ViewerScaffold(
      title: document.name,
      document: document,
      typeLabel: 'PowerPoint',
      child: FutureBuilder<List<PptxSlide>>(
        future: File(document.path).readAsBytes().then((b) => pptxSlides(b)),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadingError(error: snapshot.error);
          }
          if (!snapshot.hasData) return const _LoadingError();
          final slides = snapshot.data!;
          return ListView.separated(
            padding: const EdgeInsets.all(18),
            itemCount: slides.length,
            separatorBuilder: (_, _) => const SizedBox(height: 16),
            itemBuilder: (context, i) {
              final slide = slides[i];
              return Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.pureWhite,
                  border: Border.all(color: AppTheme.border),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Slide ${i + 1}',
                      style: const TextStyle(
                        color: AppTheme.goldDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        letterSpacing: 0.6,
                      ),
                    ),
                    if (slide.imageBytes != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(slide.imageBytes!),
                      ),
                    ],
                    if (slide.text.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        slide.text,
                        style: const TextStyle(fontSize: 14.5, height: 1.5),
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// Plain-text family viewer (.txt/.md/.csv/.json).
class TextFileViewScreen extends StatelessWidget {
  final DocumentModel document;
  const TextFileViewScreen({super.key, required this.document});

  @override
  Widget build(BuildContext context) {
    return _ViewerScaffold(
      title: document.name,
      document: document,
      typeLabel: document.typeLabel,
      onEdit: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => TextEditorScreen(document: document)),
      ),
      child: FutureBuilder<String>(
        future: File(document.path)
            .readAsBytes()
            .then((b) => decodeTextFile(b)),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _LoadingError(error: snapshot.error);
          }
          if (!snapshot.hasData) return const _LoadingError();
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: SelectableText(
              snapshot.data!,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13.5,
                height: 1.5,
                color: AppTheme.obsidian,
              ),
            ),
          );
        },
      ),
    );
  }
}
