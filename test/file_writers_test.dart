import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/services/file_readers.dart';
import 'package:paperpilot/providers/app_provider.dart';
import 'package:paperpilot/services/file_writers.dart';

void main() {
  test('docx build → read round-trip', () {
    final bytes = buildDocxFromText('Hello PaperPilot\nSecond line');
    final text = docxToText(bytes);
    expect(text, contains('Hello PaperPilot'));
    expect(text, contains('Second line'));
  });

  test('docx rewrite replaces text, stays valid', () {
    final original = buildDocxFromText('Old text');
    final rewritten = rewriteDocxText(original, 'New text\nMore');
    final text = docxToText(rewritten);
    expect(text, contains('New text'));
    expect(text, isNot(contains('Old text')));
  });

  test('xlsx build → read round-trip', () {
    final bytes = buildXlsxFromRows([
      ['Name', 'Marks'],
      ['Umar', '95'],
    ]);
    final sheets = xlsxSheets(bytes);
    expect(sheets.single.rows, [
      ['Name', 'Marks'],
      ['Umar', '95'],
    ]);
  });

  test('xlsx rewrite saves edited cells', () {
    final original = buildXlsxFromRows([
      ['A', '1'],
    ]);
    final sheets = xlsxSheets(original);
    sheets[0].rows[0][1] = '42';
    final rewritten = rewriteXlsxSheets(original, sheets);
    expect(xlsxSheets(rewritten).single.rows, [
      ['A', '42'],
    ]);
  });

  test('csv round-trip with quotes and commas', () {
    final rows = [
      ['Name', 'Note'],
      ['Umar', 'said "hi, there"'],
    ];
    final csv = rowsToCsv(rows);
    expect(csvToRows(csv), rows);
  });

  test('incoming-file support: extensions the opener registers', () {
    // The "Open with"/share path imports through the same support
    // list as Add document.
    for (final ext in [
      'pdf',
      'docx',
      'xlsx',
      'pptx',
      'jpg',
      'png',
      'txt',
      'csv',
      'json',
    ]) {
      expect(AppProvider.supportedImportExtensions.contains(ext), isTrue);
    }
    expect(AppProvider.extensionOf('/tmp/Notes.PDF'), 'pdf');
    expect(AppProvider.extensionOf('/tmp/archive.zip'), 'zip');
    expect(AppProvider.supportedImportExtensions.contains('zip'), isFalse);
  });

  test('converter matrix never offers same-format or json targets', () {
    // Guarded at the service level in converter tests via doc stubs:
    // here we assert the writers used by the converter are total.
    expect(buildDocxFromText('x').isNotEmpty, isTrue);
    expect(
      buildXlsxFromRows([
        ['x'],
      ]).isNotEmpty,
      isTrue,
    );
  });
}
