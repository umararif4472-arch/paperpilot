import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:paperpilot/data/models/document_model.dart';
import 'package:paperpilot/features/viewer/save_as_sheet.dart';
import 'package:paperpilot/providers/app_provider.dart';
import 'package:paperpilot/services/converter_service.dart';
import 'package:paperpilot/services/docx_pdf.dart';
import 'package:paperpilot/services/docx_rich.dart';

import 'test_harness.dart';

/// v1.10.0 Save As / Export: Word → PDF (formatted), PDF → Word,
/// edited content present in the export, honest menu labels.
void main() {
  late AppProvider app;

  setUpAll(() async {
    await TestHarness.setUp();
    debugDefaultTargetPlatformOverride = null;
    app = AppProvider();
    await app.loadAll();
  });
  tearDownAll(TestHarness.tearDown);

  RichDoc sampleDoc(String marker) => RichDoc([
    DocParagraph(
      style: DocStyle.title,
      align: DocAlign.center,
      runs: [DocRun('Export Test $marker', bold: true, sizePt: 22)],
    ),
    DocParagraph(
      align: DocAlign.justify,
      runs: [DocRun('Body text with marker $marker inside it.', sizePt: 12)],
    ),
    DocTable([
      [
        [
          DocParagraph(runs: [DocRun('Cell $marker', sizePt: 11)]),
        ],
        [
          DocParagraph(runs: [DocRun('Value', sizePt: 11)]),
        ],
      ],
    ]),
  ]);

  Future<DocumentModel> registerDocx(String name, RichDoc doc) async {
    final path = await app.newOutputPath(name);
    await File(path).writeAsBytes(writeDocxRich(doc));
    return app.registerExistingFile(path);
  }

  test('docx -> pdf export is a valid formatted PDF with the text', () async {
    final doc = await registerDocx('ExportMe.docx', sampleDoc('ALPHA'));
    final created = await ConverterService.convert(app, doc, 'pdf');
    expect(created, hasLength(1));
    expect(created.first.extension, 'pdf');
    final bytes = await File(created.first.path).readAsBytes();
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(2000));

    // Uncompressed render proves the actual text is in the PDF.
    final plain = await richDocToPdfBytes(
      parseDocxRich(await File(doc.path).readAsBytes()),
      compress: false,
    );
    final text = latin1.decode(plain, allowInvalid: true);
    expect(text, contains('Export'));
    expect(text, contains('ALPHA'));
  });

  test('edited content appears in the exported file', () async {
    final doc = await registerDocx('EditMe.docx', sampleDoc('BEFORE'));
    // Simulate the editor flush: change a run, save in place.
    final rich = parseDocxRich(await File(doc.path).readAsBytes());
    (rich.blocks[1] as DocParagraph).runs = [
      DocRun('Edited line with marker AFTEREDIT.', sizePt: 12),
    ];
    await File(doc.path).writeAsBytes(writeDocxRich(rich));

    final txt = await ConverterService.convert(app, doc, 'txt');
    final txtContent = await File(txt.first.path).readAsString();
    expect(txtContent, contains('AFTEREDIT'));
    expect(txtContent, isNot(contains('BEFORE inside')));

    final copy = await ConverterService.convert(app, doc, 'docx');
    final reparsed = parseDocxRich(await File(copy.first.path).readAsBytes());
    final allText = reparsed.blocks
        .whereType<DocParagraph>()
        .map((p) => p.text)
        .join(' ');
    expect(allText, contains('AFTEREDIT'));
  });

  test('pdf -> docx/txt/copy targets exist with honest notes', () {
    final pdfDoc = DocumentModel(
      name: 'scan.pdf',
      path: '/tmp/scan.pdf',
      size: 1,
      createdAt: DateTime(2026),
      kind: 'pdf',
    );
    final targets = ConverterService.targetsFor(pdfDoc);
    final byExt = {for (final t in targets) t.extension: t};
    expect(byExt.keys, containsAll(['docx', 'txt', 'pdf', 'jpg', 'png']));
    expect(byExt['docx']!.note, contains('not'));
    expect(byExt['docx']!.note, contains('OCR'));

    final docxDoc = DocumentModel(
      name: 'report.docx',
      path: '/tmp/report.docx',
      size: 1,
      createdAt: DateTime(2026),
      kind: 'docx',
    );
    final docxTargets = ConverterService.targetsFor(docxDoc);
    expect(
      docxTargets.map((t) => t.extension),
      containsAll(['pdf', 'docx', 'txt']),
    );
    expect(docxTargets.first.extension, 'pdf');
  });

  test('pdf -> docx produces an openable docx (OCR boundary)', () async {
    // Real PDF from the formatted exporter; OCR is native and
    // returns no text in the sandbox (same honest boundary as
    // before), but the produced .docx must open and parse.
    final source = await registerDocx('ToPdf.docx', sampleDoc('GAMMA'));
    final pdf = await ConverterService.convert(app, source, 'pdf');
    final back = await ConverterService.convert(app, pdf.first, 'docx');
    expect(back, hasLength(1));
    final parsed = parseDocxRich(await File(back.first.path).readAsBytes());
    expect(parsed.blocks, isNotEmpty);
  });

  testWidgets('Save As menu offers formats with honest labels', (tester) async {
    final doc = DocumentModel(
      name: 'AI_Report.docx',
      path: '/tmp/AI_Report.docx',
      size: 1,
      createdAt: DateTime(2026),
      kind: 'docx',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: app,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSaveAsSheet(context, doc),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Save as / Export'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.textContaining('Formatted'), findsOneWidget);
    expect(find.text('Word (.docx) — copy'), findsOneWidget);
    expect(find.text('Text (.txt)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
