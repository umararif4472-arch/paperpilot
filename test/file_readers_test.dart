import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/services/file_readers.dart';

Uint8List zipOf(Map<String, String> entries) {
  final archive = Archive();
  entries.forEach((name, content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  test('docx text extraction joins paragraphs', () {
    final bytes = zipOf({
      'word/document.xml': '''
<?xml version="1.0"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p><w:r><w:t>Operating Systems</w:t></w:r></w:p>
    <w:p><w:r><w:t>Lecture</w:t></w:r><w:r><w:t> notes</w:t></w:r></w:p>
  </w:body>
</w:document>''',
    });
    final text = docxToText(bytes);
    expect(text, contains('Operating Systems'));
    expect(text, contains('Lecture notes'));
    expect(text.split('\n\n').length, 2);
  });

  test('xlsx extraction resolves shared strings and numbers', () {
    final bytes = zipOf({
      'xl/workbook.xml': '''
<?xml version="1.0"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheets><sheet name="Marks" sheetId="1"/></sheets>
</workbook>''',
      'xl/sharedStrings.xml': '''
<?xml version="1.0"?>
<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <si><t>Name</t></si><si><t>Umar</t></si>
</sst>''',
      'xl/worksheets/sheet1.xml': '''
<?xml version="1.0"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>
    <row><c t="s"><v>0</v></c><c><v>95</v></c></row>
    <row><c t="s"><v>1</v></c><c><v>88</v></c></row>
  </sheetData>
</worksheet>''',
    });
    final sheets = xlsxSheets(bytes);
    expect(sheets.length, 1);
    expect(sheets.first.name, 'Marks');
    expect(sheets.first.rows, [
      ['Name', '95'],
      ['Umar', '88'],
    ]);
  });

  test('pptx extraction reads slide text in order', () {
    final bytes = zipOf({
      'ppt/slides/slide2.xml': '''
<?xml version="1.0"?>
<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody><a:p><a:r><a:t>Second</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''',
      'ppt/slides/slide1.xml': '''
<?xml version="1.0"?>
<p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody><a:p><a:r><a:t>First slide</a:t></a:r></a:p></p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''',
    });
    final slides = pptxSlides(bytes);
    expect(slides.length, 2);
    expect(slides[0].text, 'First slide');
    expect(slides[1].text, 'Second');
  });

  test('text decode tolerates content', () {
    expect(decodeTextFile(utf8.encode('hello,world')), 'hello,world');
  });
}
