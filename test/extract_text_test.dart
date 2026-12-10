import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/providers/app_provider.dart';
import 'package:paperpilot/services/converter_service.dart';

import 'test_harness.dart';

/// v1.8.0 fetch-text: extracted text saved as .txt lands in the
/// Library as a normal text file — re-readable, editable and
/// convertible. (The OCR engines themselves are native; in the
/// sandbox they return no text, the same honest boundary as
/// PDF->docx. This tests everything around the engine.)
void main() {
  late AppProvider app;

  setUpAll(() async {
    await TestHarness.setUp();
    app = AppProvider();
    await app.loadAll();
  });

  tearDownAll(TestHarness.tearDown);

  test('save extracted text as .txt round-trips through the library', () async {
    const extracted = 'Operating Systems\nProcess scheduling notes';
    final path = await app.newOutputPath('Extracted text.txt');
    await File(path).writeAsString(extracted);
    final doc = await app.registerExistingFile(path);

    expect(doc.extension, 'txt');
    expect(app.documents.any((d) => d.path == doc.path), isTrue);
    expect(await File(doc.path).readAsString(), extracted);

    // Convertible like any text file.
    final targets = ConverterService.targetsFor(doc)
        .map((t) => t.extension)
        .toList();
    expect(targets, contains('pdf'));
    expect(targets, contains('docx'));

    // And it converts for real.
    final created = await ConverterService.convert(app, doc, 'pdf');
    expect(created, isNotEmpty);
    final bytes = await File(created.first.path).readAsBytes();
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
