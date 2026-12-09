import '../../core/human_error.dart';

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/document_model.dart';
import '../../providers/app_provider.dart';

/// Image editor: rotate, crop, filters (B&W / sepia) and freehand
/// markup, saved as a NEW JPG or PNG in the library (the original
/// is never overwritten). Markup strokes are stored as fractions
/// of the image size, so they bake at full resolution accurately.
class ImageEditScreen extends StatefulWidget {
  final DocumentModel document;
  const ImageEditScreen({super.key, required this.document});

  @override
  State<ImageEditScreen> createState() => _ImageEditScreenState();
}

class _Stroke {
  final List<Offset> points; // fractions of image size (0..1)
  final Color color;
  final double width;
  _Stroke(this.points, this.color, this.width);
}

class _ImageEditScreenState extends State<ImageEditScreen> {
  Uint8List? _bytes;
  Size? _imageSize;
  bool _busy = false;
  bool _drawMode = false;
  final List<_Stroke> _strokes = [];
  _Stroke? _current;
  Color _penColor = AppTheme.gold;

  @override
  void initState() {
    super.initState();
    _setBytes(null);
  }

  Future<void> _setBytes(Uint8List? initial) async {
    final bytes = initial ?? await File(widget.document.path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    if (mounted) {
      setState(() {
        _bytes = bytes;
        _imageSize = Size(
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        );
      });
    }
  }

  Future<void> _transform(img.Image Function(img.Image) op) async {
    if (_bytes == null) return;
    setState(() => _busy = true);
    try {
      final decoded = img.decodeImage(_bytes!)!;
      final result = op(decoded);
      _strokes.clear();
      await _setBytes(Uint8List.fromList(img.encodeJpg(result, quality: 92)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              humanError(e, fallback: 'That edit could not be applied.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _crop() async {
    if (_bytes == null) return;
    final controller = CropController();
    final cropped = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (cropContext) => Scaffold(
          appBar: AppBar(
            title: const Text('Crop image'),
            actions: [
              TextButton(
                onPressed: () => controller.crop(),
                child: const Text(
                  'Apply',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppTheme.goldDark,
                  ),
                ),
              ),
            ],
          ),
          body: Crop(
            image: _bytes!,
            controller: controller,
            onCropped: (result) {
              switch (result) {
                case CropSuccess(:final croppedImage):
                  Navigator.pop(cropContext, croppedImage);
                case CropFailure(:final cause):
                  ScaffoldMessenger.of(cropContext).showSnackBar(
                    SnackBar(content: Text('Crop failed: $cause')),
                  );
              }
            },
          ),
        ),
      ),
    );
    if (cropped != null && mounted) {
      _strokes.clear();
      await _setBytes(cropped);
    }
  }

  /// Bakes the markup strokes into the image at full resolution.
  Future<Uint8List> _bakeMarkup() async {
    final codec = await ui.instantiateImageCodec(_bytes!);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(image, Offset.zero, Paint());
    for (final stroke in _strokes) {
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.width * image.width / 300
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      Offset toPx(Offset f) => Offset(f.dx * image.width, f.dy * image.height);
      for (var i = 0; i + 1 < stroke.points.length; i++) {
        canvas.drawLine(
          toPx(stroke.points[i]),
          toPx(stroke.points[i + 1]),
          paint,
        );
      }
    }
    final picture = recorder.endRecording();
    final baked = await picture.toImage(image.width, image.height);
    final data = await baked.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Future<void> _save() async {
    if (_bytes == null) return;
    final app = context.read<AppProvider>();
    final format = await showDialog<String>(
      context: context,
      builder: (d) => SimpleDialog(
        title: const Text('Save edited image as'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, 'jpg'),
            child: const Text('JPG (smaller)'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(d, 'png'),
            child: const Text('PNG (lossless)'),
          ),
        ],
      ),
    );
    if (format == null || !mounted) return;
    setState(() => _busy = true);
    try {
      var bytes = _strokes.isEmpty ? _bytes! : await _bakeMarkup();
      if (format == 'jpg') {
        final decoded = img.decodeImage(bytes)!;
        bytes = Uint8List.fromList(img.encodeJpg(decoded, quality: 92));
      }
      final stem = widget.document.name.replaceAll(
        RegExp(r'\.(jpg|jpeg|png)$', caseSensitive: false),
        '',
      );
      final out = await app.newOutputPath('Edited_$stem.$format');
      await File(out).writeAsBytes(bytes);
      await app.registerExistingFile(out, subjectId: widget.document.subjectId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Edited image saved to your library.')),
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
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Edit ${widget.document.name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: _bytes == null || _busy ? null : _save,
            child: const Text(
              'Save',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppTheme.goldDark,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _bytes == null || _imageSize == null
                ? const Center(child: CircularProgressIndicator())
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final size = _imageSize!;
                      final scale = (constraints.maxWidth / size.width).clamp(
                        0.0,
                        constraints.maxHeight / size.height,
                      );
                      final display = Size(
                        size.width * scale,
                        size.height * scale,
                      );
                      return Center(
                        child: SizedBox(
                          width: display.width,
                          height: display.height,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Image.memory(
                                  _bytes!,
                                  fit: BoxFit.fill,
                                  key: ValueKey(_bytes.hashCode),
                                ),
                              ),
                              if (_drawMode)
                                Positioned.fill(
                                  child: GestureDetector(
                                    onPanStart: (d) {
                                      _current = _Stroke(
                                        [
                                          Offset(
                                            d.localPosition.dx / display.width,
                                            d.localPosition.dy / display.height,
                                          ),
                                        ],
                                        _penColor,
                                        5,
                                      );
                                      setState(() => _strokes.add(_current!));
                                    },
                                    onPanUpdate: (d) {
                                      _current?.points.add(
                                        Offset(
                                          d.localPosition.dx / display.width,
                                          d.localPosition.dy / display.height,
                                        ),
                                      );
                                      setState(() {});
                                    },
                                    onPanEnd: (_) => _current = null,
                                    child: CustomPaint(
                                      painter: _FractionStrokePainter(_strokes),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (_drawMode)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final color in [
                    AppTheme.gold,
                    const Color(0xFFD64541),
                    AppTheme.obsidian,
                    Colors.white,
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: GestureDetector(
                        onTap: () => setState(() => _penColor = color),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _penColor == color
                                  ? AppTheme.goldDark
                                  : AppTheme.border,
                              width: _penColor == color ? 3 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Undo stroke',
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(() => _strokes.removeLast()),
                    icon: const Icon(Icons.undo_rounded),
                  ),
                ],
              ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  _toolButton(
                    Icons.rotate_left_rounded,
                    'Rotate',
                    () => _transform((i) => img.copyRotate(i, angle: -90)),
                  ),
                  _toolButton(Icons.crop_rounded, 'Crop', _crop),
                  _toolButton(
                    Icons.contrast_rounded,
                    'B&W',
                    () => _transform(img.grayscale),
                  ),
                  _toolButton(
                    Icons.filter_vintage_outlined,
                    'Sepia',
                    () => _transform((i) => img.sepia(i, amount: 0.75)),
                  ),
                  _toolButton(
                    Icons.draw_outlined,
                    _drawMode ? 'Drawing…' : 'Draw',
                    () => setState(() => _drawMode = !_drawMode),
                    active: _drawMode,
                  ),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Saved as a new image — your original stays untouched.',
              style: TextStyle(color: AppTheme.mutedText, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolButton(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool active = false,
  }) {
    return ActionChip(
      avatar: Icon(icon, size: 17, color: AppTheme.goldDark),
      label: Text(label),
      backgroundColor: active ? AppTheme.champagne : null,
      onPressed: _busy ? null : onTap,
    );
  }
}

/// Draws strokes stored as fractions of the image (0..1) into the
/// current display rect.
class _FractionStrokePainter extends CustomPainter {
  final List<_Stroke> strokes;
  _FractionStrokePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.width
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      Offset toPx(Offset f) => Offset(f.dx * size.width, f.dy * size.height);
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
  bool shouldRepaint(covariant _FractionStrokePainter old) => true;
}
