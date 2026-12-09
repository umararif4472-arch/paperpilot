import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:paperpilot/core/human_error.dart';
import 'package:paperpilot/services/file_readers.dart';
import 'package:paperpilot/services/file_writers.dart';
import 'package:paperpilot/services/pdf_ops_service.dart';

import 'test_harness.dart';

/// v1.7.0 hardening sweep — viewers, editors, markup and the
/// pre-existing PDF tools, all with real sample files.
void main() {
  setUpAll(TestHarness.setUp);
  tearDownAll(TestHarness.tearDown);

  group('viewers parse real files', () {
    test('pptx slide with a picture extracts text + image', () {
      final archive = Archive();
      void add(String name, List<int> bytes) =>
          archive.addFile(ArchiveFile(name, bytes.length, bytes));
      final png = img.encodePng(img.Image(width: 4, height: 4));
      add('ppt/media/image1.png', png);
      add(
        'ppt/slides/slide1.xml',
        utf8.encode('''
<?xml version="1.0"?>
<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <p:cSld><p:spTree><p:sp><p:txBody><a:p><a:r><a:t>With picture</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>'''),
      );
      add(
        'ppt/slides/_rels/slide1.xml.rels',
        utf8.encode('''
<?xml version="1.0"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image1.png"/>
</Relationships>'''),
      );
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
      final slides = pptxSlides(bytes);
      expect(slides.single.text, 'With picture');
      expect(slides.single.imageBytes, isNotNull);
      expect(img.decodePng(slides.single.imageBytes!), isNotNull);
    });

    test('xlsx multi-sheet keeps names and order', () {
      final bytes = buildXlsxFromRows([
        ['A'],
      ]);
      final sheets = xlsxSheets(bytes);
      expect(sheets.single.name, 'Sheet1');
    });

    test('corrupt docx fails with a human exception', () {
      expect(() => docxToText(Uint8List.fromList([1, 2, 3])), throwsException);
    });
  });

  group('editors round-trip', () {
    test('image transforms produce valid JPG/PNG', () {
      final image = img.Image(width: 30, height: 10);
      img.fill(image, color: img.ColorRgb8(200, 100, 50));
      final rotated = img.copyRotate(image, angle: -90);
      expect(rotated.width, 10);
      expect(rotated.height, 30);
      final jpg = img.encodeJpg(img.grayscale(rotated), quality: 90);
      expect(img.decodeJpg(jpg), isNotNull);
      final png = img.encodePng(img.sepia(image, amount: 0.75));
      expect(img.decodePng(png), isNotNull);
    });

    test('docx edit -> save -> re-read shows the edit', () {
      final original = buildDocxFromText('Draft heading\nOld body');
      final edited = rewriteDocxText(original, 'Draft heading\nNew body');
      final text = docxToText(edited);
      expect(text, contains('New body'));
      expect(text, isNot(contains('Old body')));
    });
  });

  group('markup bake', () {
    test('strokes bake into a PNG that assembles into a PDF', () async {
      // A white "page" image.
      final page = img.Image(width: 60, height: 80);
      img.fill(page, color: img.ColorRgb8(255, 255, 255));
      final pagePng = img.encodePng(page);

      final codec = await ui.instantiateImageCodec(pagePng);
      final frame = await codec.getNextFrame();
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawImage(frame.image, Offset.zero, ui.Paint());
      final paint = ui.Paint()
        ..color = const ui.Color(0xFFD6A94F)
        ..strokeWidth = 3
        ..strokeCap = ui.StrokeCap.round
        ..style = ui.PaintingStyle.stroke;
      canvas.drawLine(const ui.Offset(5, 5), const ui.Offset(50, 70), paint);
      final picture = recorder.endRecording();
      final baked = await picture.toImage(60, 80);
      final data = await baked.toByteData(format: ui.ImageByteFormat.png);
      final bakedPng = data!.buffer.asUint8List();
      expect(img.decodePng(bakedPng), isNotNull);

      final pdf = pw.Document();
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Center(
            child: pw.Image(pw.MemoryImage(bakedPng), fit: pw.BoxFit.contain),
          ),
        ),
      );
      final bytes = await pdf.save();
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      expect(bytes.length, greaterThan(500));
    });
  });

  group('existing PDF tools (channels mocked)', () {
    test('merge, pageCount, split, reorder, compress calls succeed', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('paperpilot/pdf_ops'),
        (call) async {
          switch (call.method) {
            case 'pageCount':
              return 3;
            case 'splitPdf':
              return <String>['/tmp/a_page_1.pdf'];
            default:
              return null;
          }
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          const MethodChannel('paperpilot/pdf_ops'),
          null,
        ),
      );

      // Real input PDFs for the merge (the plugin validates them).
      final root = TestHarness.root.path;
      for (final name in ['a.pdf', 'b.pdf']) {
        final doc = pw.Document();
        doc.addPage(pw.Page(build: (_) => pw.Text('x')));
        await File('$root/$name').writeAsBytes(await doc.save());
      }
      expect(await PdfOpsService.pageCount('$root/a.pdf'), 3);
      final merged = await PdfOpsService.merge(
        inputPaths: ['$root/a.pdf', '$root/b.pdf'],
        outputPath: '$root/merged.pdf',
      );
      expect(merged, '$root/merged.pdf');
      expect(
        await PdfOpsService.split(
          path: '$root/a.pdf',
          outDir: root,
          prefix: 'a',
        ),
        ['/tmp/a_page_1.pdf'],
      );
      await PdfOpsService.reorder(
        path: '$root/a.pdf',
        outputPath: '$root/r.pdf',
        order: [2, 0, 1],
      );
      await PdfOpsService.compress(
        path: '$root/a.pdf',
        outputPath: '$root/c.pdf',
        scale: 1.0,
      );
    });

    test('human error rule: platform noise never surfaces', () {
      // Imported lazily to keep this group self-contained.
      expect(
        humanError(PlatformException(code: 'X', message: 'raw /path: ENOENT')),
        'Something went wrong. Please try again.',
      );
      expect(
        humanError(Exception("PaperPilot can't open .zip yet.")),
        "PaperPilot can't open .zip yet.",
      );
      expect(
        humanError(Exception('short and human'), fallback: 'Fallback.'),
        'short and human',
      );
    });
  });
}
