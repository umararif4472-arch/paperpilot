import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';

import '../../core/human_error.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';
import '../../services/pdf_ops_service.dart';
import 'annotation_objects.dart';

enum _Tool { draw, highlight, text, sign }

class _Stroke {
  final List<Offset> points; // fractions of page size
  final Color color;
  final double width;
  final bool highlight;
  _Stroke(this.points, this.color, this.width, this.highlight);
}

class _PageMarks {
  final List<_Stroke> strokes = [];
  final List<TextObject> texts = [];
  final List<SignObject> signs = [];
  bool get isEmpty => strokes.isEmpty && texts.isEmpty && signs.isEmpty;
}

/// PDF markup: draw, highlight, add text (also how form fields are
/// filled — text placed on the page), and sign with a drawn
/// signature. Placed text and signatures are movable objects:
/// tap to select, drag to move, double-tap text to edit it again,
/// resize and delete from the selection bar (v1.8.0). Saved as a
/// NEW annotated PDF; the copy is image-based and says so.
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

  /// The selected text/sign object on the current page, if any.
  Object? _selected;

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
        _selected = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Now tap the page to place it.')),
      );
    }
  }

  Future<String?> _askText(String title, String initial) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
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
            child: Text(initial.isEmpty ? 'Place' : 'Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _placeAt(Offset fraction) async {
    if (_tool == _Tool.text) {
      final text = await _askText('Add text', '');
      if (text != null && text.isNotEmpty && mounted) {
        final object = TextObject(fraction, text);
        setState(() {
          _currentMarks.texts.add(object);
          _selected = object;
        });
      }
    } else if (_tool == _Tool.sign && _signature != null) {
      final object = SignObject(fraction, _signature!);
      setState(() {
        _currentMarks.signs.add(object);
        _selected = object;
      });
    } else {
      setState(() => _selected = null);
    }
  }

  Future<void> _editSelectedText() async {
    final selected = _selected;
    if (selected is! TextObject) return;
    final text = await _askText('Edit text', selected.text);
    if (text != null && text.isNotEmpty && mounted) {
      setState(() => selected.text = text);
    }
  }

  void _deleteSelected() {
    final selected = _selected;
    setState(() {
      if (selected is TextObject) _currentMarks.texts.remove(selected);
      if (selected is SignObject) _currentMarks.signs.remove(selected);
      _selected = null;
    });
  }

  void _undo() {
    setState(() {
      final m = _currentMarks;
      Object? removed;
      if (m.signs.isNotEmpty) {
        removed = m.signs.removeLast();
      } else if (m.texts.isNotEmpty) {
        removed = m.texts.removeLast();
      } else if (m.strokes.isNotEmpty) {
        m.strokes.removeLast();
      }
      if (identical(removed, _selected)) _selected = null;
    });
  }

  Future<void> _save() async {
    final app = context.read<AppProvider>();
    setState(() {
      _saving = true;
      _selected = null;
    });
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

  /// Bake one page at full resolution. Objects render at their
  /// final fraction positions — exactly as shown on screen.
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
    for (final object in marks.texts) {
      final painter = TextPainter(
        text: TextSpan(
          text: object.text,
          style: TextStyle(
            color: AppTheme.obsidian,
            fontSize: image.width * 0.028 * object.sizeScale,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, toPx(object.at));
    }
    for (final object in marks.signs) {
      final sigCodec = await ui.instantiateImageCodec(object.png);
      final sigFrame = await sigCodec.getNextFrame();
      final width = image.width * object.widthFraction;
      final height = width * sigFrame.image.height / sigFrame.image.width;
      canvas.drawImageRect(
        sigFrame.image,
        Rect.fromLTWH(
          0,
          0,
          sigFrame.image.width.toDouble(),
          sigFrame.image.height.toDouble(),
        ),
        Rect.fromLTWH(toPx(object.at).dx, toPx(object.at).dy, width, height),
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
                    'your original stays untouched. Tap placed text or '
                    'a signature to move, edit or resize it.',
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
                            ? () => setState(() {
                                _page--;
                                _selected = null;
                              })
                            : null,
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Text(
                        'Page ${_page + 1} of ${_pages.length}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      IconButton(
                        onPressed: _page < _pages.length - 1
                            ? () => setState(() {
                                _page++;
                                _selected = null;
                              })
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _pageCanvas()),
                if (_selected != null) _selectionBar(),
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
                          onPressed: _undo,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _selectionBar() {
    final selected = _selected;
    return Container(
      color: AppTheme.champagne.withValues(alpha: 0.45),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (selected is TextObject) ...[
            IconButton(
              tooltip: 'Edit text',
              onPressed: _editSelectedText,
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'Smaller text',
              onPressed: () => setState(
                () => selected.sizeScale = clampedTextScale(
                  selected.sizeScale - 0.15,
                ),
              ),
              icon: const Text(
                'A-',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              tooltip: 'Bigger text',
              onPressed: () => setState(
                () => selected.sizeScale = clampedTextScale(
                  selected.sizeScale + 0.15,
                ),
              ),
              icon: const Text(
                'A+',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
          ],
          if (selected is SignObject) ...[
            IconButton(
              tooltip: 'Smaller signature',
              onPressed: () => setState(
                () => selected.widthFraction = clampedSignWidth(
                  selected.widthFraction - 0.05,
                ),
              ),
              icon: const Icon(Icons.zoom_out_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'Bigger signature',
              onPressed: () => setState(
                () => selected.widthFraction = clampedSignWidth(
                  selected.widthFraction + 0.05,
                ),
              ),
              icon: const Icon(Icons.zoom_in_outlined, size: 20),
            ),
          ],
          IconButton(
            tooltip: 'Delete',
            onPressed: _deleteSelected,
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
          ),
          IconButton(
            tooltip: 'Done',
            onPressed: () => setState(() => _selected = null),
            icon: const Icon(Icons.check_rounded, size: 20),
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
            child: LayoutBuilder(
              builder: (context, pageConstraints) {
                final size = Size(
                  pageConstraints.maxWidth,
                  pageConstraints.maxHeight,
                );
                Offset fractionOf(Offset local) =>
                    Offset(local.dx / size.width, local.dy / size.height);
                return Stack(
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
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) => _placeAt(fractionOf(d.localPosition)),
                        onPanStart: (d) {
                          if (_tool != _Tool.draw && _tool != _Tool.highlight) {
                            return;
                          }
                          _current = _Stroke(
                            [fractionOf(d.localPosition)],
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
                          _current!.points.add(fractionOf(d.localPosition));
                          setState(() {});
                        },
                        onPanEnd: (_) => _current = null,
                        child: CustomPaint(
                          painter: _StrokesPainter(_currentMarks.strokes),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                    for (final object in _currentMarks.texts)
                      _textObjectWidget(object, size),
                    for (final object in _currentMarks.signs)
                      _signObjectWidget(object, size),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _textObjectWidget(TextObject object, Size pageSize) {
    final selected = identical(object, _selected);
    return Positioned(
      left: object.at.dx * pageSize.width,
      top: object.at.dy * pageSize.height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selected = object),
        onDoubleTap: () {
          setState(() => _selected = object);
          _editSelectedText();
        },
        onPanStart: (_) => setState(() => _selected = object),
        onPanUpdate: (d) => setState(
          () => object.at = movedFraction(
            object.at,
            Offset(d.delta.dx / pageSize.width, d.delta.dy / pageSize.height),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: selected
              ? BoxDecoration(
                  border: Border.all(color: AppTheme.goldDark, width: 1.6),
                  borderRadius: BorderRadius.circular(4),
                  color: AppTheme.gold.withValues(alpha: 0.12),
                )
              : null,
          child: Text(
            object.text,
            style: TextStyle(
              color: AppTheme.obsidian,
              fontSize: 15 * object.sizeScale,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _signObjectWidget(SignObject object, Size pageSize) {
    final selected = identical(object, _selected);
    final width = object.widthFraction * pageSize.width;
    return Positioned(
      left: object.at.dx * pageSize.width,
      top: object.at.dy * pageSize.height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selected = object),
        onPanStart: (_) => setState(() => _selected = object),
        onPanUpdate: (d) => setState(
          () => object.at = movedFraction(
            object.at,
            Offset(d.delta.dx / pageSize.width, d.delta.dy / pageSize.height),
          ),
        ),
        child: Container(
          decoration: selected
              ? BoxDecoration(
                  border: Border.all(color: AppTheme.goldDark, width: 1.6),
                  borderRadius: BorderRadius.circular(4),
                  color: AppTheme.gold.withValues(alpha: 0.08),
                )
              : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Image.memory(object.png, width: width, fit: BoxFit.contain),
              if (selected)
                Positioned(
                  right: -10,
                  bottom: -10,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: (d) => setState(
                      () => object.widthFraction = clampedSignWidth(
                        object.widthFraction + d.delta.dx / pageSize.width,
                      ),
                    ),
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: const BoxDecoration(
                        color: AppTheme.goldDark,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.open_in_full_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StrokesPainter extends CustomPainter {
  final List<_Stroke> strokes;
  _StrokesPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    Offset toPx(Offset f) => Offset(f.dx * size.width, f.dy * size.height);
    for (final stroke in strokes) {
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
  }

  @override
  bool shouldRepaint(covariant _StrokesPainter old) => true;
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
