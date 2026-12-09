import '../../core/human_error.dart';

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/pdf_ops_service.dart';

enum _Tool { draw, highlight, text, sign }

class _Stroke {
  final List<Offset> points; // fractions of page size
  final Color color;
  final double width;
  final bool highlight;
  _Stroke(this.points, this.color, this.width, this.highlight);
}

class _TextStamp {
  final Offset at; // fraction
  final String text;
  _TextStamp(this.at, this.text);
}

class _SignStamp {
  final Offset at; // fraction (top-left)
  final Uint8List png;
  _SignStamp(this.at, this.png);
}

class _PageMarks {
  final List<_Stroke> strokes = [];
  final List<_TextStamp> texts = [];
  final List<_SignStamp> signs = [];
  bool get isEmpty => strokes.isEmpty && texts.isEmpty && signs.isEmpty;
}

/// PDF markup: draw, highlight, add text (also how form fields are
/// filled — text placed on the page), and sign with a drawn
/// signature. Saved as a NEW annotated PDF. Honest note shown in
/// the UI: the annotated copy is image-based.
class PdfMarkupScreen extends StatefulWidget {
  final DocumentModel document;
  const PdfMarkupScreen({super.key, required this.document});

  @override
  State<PdfMarkupScreen> createState() => _PdfMarkupScreenState();
}

class _PdfMarkupScreenState extends State<PdfMarkupScreen> {
  List<String> _pages = [];
  List<_PageMarks> _marks = [];
  Object? _error;
  bool _loading = true;
  bool _saving = false;
  int _page = 0;
  _Tool _tool = _Tool.draw;
  _Stroke? _current;
  Uint8List? _signature;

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
        outputDir: '$dir/markup_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) {
        setState(() {
          _pages = pages;
          _marks = [for (final _ in pages) _PageMarks()];
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  _PageMarks get _currentMarks => _marks[_page];

  Future<void> _captureSignature() async {
    final strokes = <List<Offset>>[];
    List<Offset>? current;
    final result = await showDialog<Uint8List>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Draw your signature'),
        content: Container(
          width: 300,
          height: 150,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppTheme.border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: StatefulBuilder(
            builder: (context, setLocal) => GestureDetector(
              onPanStart: (e) {
                current = [e.localPosition];
                strokes.add(current!);
                setLocal(() {});
              },
              onPanUpdate: (e) {
                current?.add(e.localPosition);
                setLocal(() {});
              },
              onPanEnd: (_) => current = null,
              child: CustomPaint(
                painter: _SignaturePainter(strokes),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              strokes.clear();
            },
            child: const Text('Clear'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final recorder = ui.PictureRecorder();
              final canvas = Canvas(recorder);
              _SignaturePainter(strokes).paint(canvas, const Size(300, 150));
              final picture = recorder.endRecording();
              final image = await picture.toImage(300, 150);
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (d.mounted) Navigator.pop(d, data!.buffer.asUint8List());
            },
            child: const Text('Use signature'),
          ),
        ],
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _signature = result;
        _tool = _Tool.sign;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Now tap the page to place it.')),
      );
    }
  }

  Future<void> _placeAt(Offset fraction) async {
    if (_tool == _Tool.text) {
      final controller = TextEditingController();
      final text = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Add text'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Text (fills form fields visually)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(d, controller.text.trim()),
              child: const Text('Place'),
            ),
          ],
        ),
      );
      if (text != null && text.isNotEmpty && mounted) {
        setState(() => _currentMarks.texts.add(_TextStamp(fraction, text)));
      }
    } else if (_tool == _Tool.sign && _signature != null) {
      setState(
        () => _currentMarks.signs.add(_SignStamp(fraction, _signature!)),
      );
    }
  }

  Future<void> _save() async {
    final app = context.read<AppProvider>();
    setState(() => _saving = true);
    try {
      final out = pw.Document();
      for (var i = 0; i < _pages.length; i++) {
        final baked = await _bakePage(i);
        final image = pw.MemoryImage(baked);
        out.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (_) =>
                pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain)),
          ),
        );
      }
      final stem = widget.document.name.replaceAll(
        RegExp(r'\.pdf$', caseSensitive: false),
        '',
      );
      final path = await app.newOutputPath('Annotated_$stem.pdf');
      await File(path).writeAsBytes(await out.save());
      await app.registerExistingFile(
        path,
        subjectId: widget.document.subjectId,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Annotated PDF saved to your library.')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              humanError(e, fallback: 'Save failed. Please try again.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<Uint8List> _bakePage(int index) async {
    final bytes = await File(_pages[index]).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final marks = _marks[index];
    if (marks.isEmpty) return bytes;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(image, Offset.zero, Paint());
    Offset toPx(Offset f) => Offset(f.dx * image.width, f.dy * image.height);
    for (final stroke in marks.strokes) {
      final paint = Paint()
        ..color = stroke.color.withValues(alpha: stroke.highlight ? 0.35 : 1)
        ..strokeWidth =
            stroke.width * image.width / 300 * (stroke.highlight ? 4 : 1)
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      for (var i = 0; i + 1 < stroke.points.length; i++) {
        canvas.drawLine(
          toPx(stroke.points[i]),
          toPx(stroke.points[i + 1]),
          paint,
        );
      }
    }
    for (final stamp in marks.texts) {
      final painter = TextPainter(
        text: TextSpan(
          text: stamp.text,
          style: TextStyle(
            color: AppTheme.obsidian,
            fontSize: image.width * 0.028,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, toPx(stamp.at));
    }
    for (final sign in marks.signs) {
      final sigCodec = await ui.instantiateImageCodec(sign.png);
      final sigFrame = await sigCodec.getNextFrame();
      final width = image.width * 0.35;
      final height = width * sigFrame.image.height / sigFrame.image.width;
      canvas.drawImageRect(
        sigFrame.image,
        Rect.fromLTWH(
          0,
          0,
          sigFrame.image.width.toDouble(),
          sigFrame.image.height.toDouble(),
        ),
        Rect.fromLTWH(toPx(sign.at).dx, toPx(sign.at).dy, width, height),
        Paint(),
      );
    }
    final picture = recorder.endRecording();
    final baked = await picture.toImage(image.width, image.height);
    final data = await baked.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Annotate ${widget.document.name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: _loading || _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Save copy',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.goldDark,
                    ),
                  ),
          ),
        ],
      ),
      body: _loading || _error != null
          ? Center(
              child: _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(28),
                      child: Text(
                        humanError(
                          _error!,
                          fallback: "Couldn't display this PDF page.",
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppTheme.mutedText),
                      ),
                    )
                  : const CircularProgressIndicator(),
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  color: AppTheme.obsidian,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: const Text(
                    'Markup is baked into a new image-based PDF copy — '
                    'your original stays untouched. Add Text is also how '
                    'form fields are filled.',
                    style: TextStyle(
                      color: AppTheme.champagne,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: _page > 0
                            ? () => setState(() => _page--)
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Text(
                        'Page ${_page + 1} of ${_pages.length}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        onPressed: _page < _pages.length - 1
                            ? () => setState(() => _page++)
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _pageCanvas()),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                    child: Wrap(
                      spacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        _toolChip(
                          Icons.draw_outlined,
                          'Draw',
                          _tool == _Tool.draw,
                          () => setState(() => _tool = _Tool.draw),
                        ),
                        _toolChip(
                          Icons.highlight_rounded,
                          'Highlight',
                          _tool == _Tool.highlight,
                          () => setState(() => _tool = _Tool.highlight),
                        ),
                        _toolChip(
                          Icons.text_fields_rounded,
                          'Add text',
                          _tool == _Tool.text,
                          () => setState(() => _tool = _Tool.text),
                        ),
                        _toolChip(
                          Icons.gesture_rounded,
                          'Sign',
                          _tool == _Tool.sign,
                          _captureSignature,
                        ),
                        ActionChip(
                          avatar: const Icon(
                            Icons.undo_rounded,
                            size: 17,
                            color: AppTheme.goldDark,
                          ),
                          label: const Text('Undo'),
                          onPressed: () => setState(() {
                            final m = _currentMarks;
                            if (m.signs.isNotEmpty) {
                              m.signs.removeLast();
                            } else if (m.texts.isNotEmpty) {
                              m.texts.removeLast();
                            } else if (m.strokes.isNotEmpty) {
                              m.strokes.removeLast();
                            }
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _toolChip(
    IconData icon,
    String label,
    bool active,
    VoidCallback onTap,
  ) {
    return ActionChip(
      avatar: Icon(icon, size: 17, color: AppTheme.goldDark),
      label: Text(label),
      backgroundColor: active ? AppTheme.champagne : null,
      onPressed: onTap,
    );
  }

  Widget _pageCanvas() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Center(
          child: AspectRatio(
            aspectRatio: 0.707,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.file(
                    File(_pages[_page]),
                    fit: BoxFit.fill,
                    key: ValueKey(_pages[_page]),
                  ),
                ),
                Positioned.fill(
                  child: GestureDetector(
                    onTapUp: (d) {
                      final size = context.size!;
                      _placeAt(
                        Offset(
                          d.localPosition.dx / size.width,
                          d.localPosition.dy / size.height,
                        ),
                      );
                    },
                    onPanStart: (d) {
                      if (_tool != _Tool.draw && _tool != _Tool.highlight) {
                        return;
                      }
                      final size = context.size!;
                      Offset f(Offset o) =>
                          Offset(o.dx / size.width, o.dy / size.height);
                      _current = _Stroke(
                        [f(d.localPosition)],
                        _tool == _Tool.highlight
                            ? const Color(0xFFFFD54F)
                            : AppTheme.gold,
                        4,
                        _tool == _Tool.highlight,
                      );
                      setState(() => _currentMarks.strokes.add(_current!));
                    },
                    onPanUpdate: (d) {
                      if (_current == null) return;
                      final size = context.size!;
                      _current!.points.add(
                        Offset(
                          d.localPosition.dx / size.width,
                          d.localPosition.dy / size.height,
                        ),
                      );
                      setState(() {});
                    },
                    onPanEnd: (_) => _current = null,
                    child: CustomPaint(
                      painter: _MarksPainter(_currentMarks),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MarksPainter extends CustomPainter {
  final _PageMarks marks;
  _MarksPainter(this.marks);

  @override
  void paint(Canvas canvas, Size size) {
    Offset toPx(Offset f) => Offset(f.dx * size.width, f.dy * size.height);
    for (final stroke in marks.strokes) {
      final paint = Paint()
        ..color = stroke.color.withValues(alpha: stroke.highlight ? 0.35 : 1)
        ..strokeWidth = stroke.width * (stroke.highlight ? 4 : 1)
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      for (var i = 0; i + 1 < stroke.points.length; i++) {
        canvas.drawLine(
          toPx(stroke.points[i]),
          toPx(stroke.points[i + 1]),
          paint,
        );
      }
    }
    for (final stamp in marks.texts) {
      final painter = TextPainter(
        text: TextSpan(
          text: stamp.text,
          style: const TextStyle(
            color: AppTheme.obsidian,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, toPx(stamp.at));
    }
    // Signature placement is shown as a gold marker until saved.
    for (final sign in marks.signs) {
      final paint = Paint()..color = AppTheme.goldDark;
      canvas.drawCircle(toPx(sign.at), 5, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MarksPainter old) => true;
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;
  _SignaturePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.obsidian
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      for (var i = 0; i + 1 < stroke.length; i++) {
        canvas.drawLine(stroke[i], stroke[i + 1], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter old) => true;
}
