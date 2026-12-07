import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'file_readers.dart';

/// Writers for Phase B/D: build and rewrite Office files in their
/// own formats, on-device. Office editing is BASIC by design —
/// text and cell values survive; rich formatting may simplify.
/// The UI labels this honestly wherever it applies.

String _escapeXml(String text) {
  return text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}

Uint8List _zipBytes(Map<String, String> entries) {
  final archive = Archive();
  entries.forEach((name, content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _rezip(Archive source, Map<String, String> replacements) {
  final archive = Archive();
  for (final file in source.files) {
    if (replacements.containsKey(file.name)) continue;
    final content = file.content as List<int>;
    archive.addFile(ArchiveFile(file.name, content.length, content));
  }
  replacements.forEach((name, content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String _docxDocumentXml(String text) {
  final paragraphs = text
      .split('\n')
      .map(
        (line) =>
            '<w:p><w:r><w:t xml:space="preserve">${_escapeXml(line)}</w:t></w:r></w:p>',
      )
      .join();
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:body>$paragraphs</w:body></w:document>';
}

const _docxContentTypes =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
    '</Types>';

const _rootRels =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
    '</Relationships>';

/// Builds a brand-new valid .docx containing [text] (one paragraph
/// per line).
Uint8List buildDocxFromText(String text) {
  return _zipBytes({
    '[Content_Types].xml': _docxContentTypes,
    '_rels/.rels': _rootRels,
    'word/document.xml': _docxDocumentXml(text),
  });
}

/// Rewrites an existing .docx with edited plain text: the document
/// body is replaced; every other part of the package is preserved.
Uint8List rewriteDocxText(Uint8List originalBytes, String newText) {
  final archive = ZipDecoder().decodeBytes(originalBytes);
  return _rezip(archive, {'word/document.xml': _docxDocumentXml(newText)});
}

String _columnName(int index) {
  var name = '';
  var n = index;
  while (true) {
    name = String.fromCharCode(65 + (n % 26)) + name;
    n = n ~/ 26 - 1;
    if (n < 0) break;
  }
  return name;
}

String _sheetXml(List<List<String>> rows) {
  final buffer = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<sheetData>',
  );
  for (var r = 0; r < rows.length; r++) {
    buffer.write('<row r="${r + 1}">');
    for (var c = 0; c < rows[r].length; c++) {
      final value = rows[r][c];
      if (value.isEmpty) continue;
      final ref = '${_columnName(c)}${r + 1}';
      final number = num.tryParse(value);
      if (number != null) {
        buffer.write('<c r="$ref"><v>$value</v></c>');
      } else {
        buffer.write(
          '<c r="$ref" t="inlineStr"><is><t xml:space="preserve">'
          '${_escapeXml(value)}</t></is></c>',
        );
      }
    }
    buffer.write('</row>');
  }
  buffer.write('</sheetData></worksheet>');
  return buffer.toString();
}

/// Builds a brand-new valid .xlsx from sheet rows.
Uint8List buildXlsxFromRows(
  List<List<String>> rows, {
  String sheetName = 'Sheet1',
}) {
  final contentTypes =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '</Types>';
  final rels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>';
  final workbook =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets><sheet name="${_escapeXml(sheetName)}" sheetId="1" r:id="rId1"/></sheets>'
      '</workbook>';
  final workbookRels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
      '</Relationships>';
  return _zipBytes({
    '[Content_Types].xml': contentTypes,
    '_rels/.rels': rels,
    'xl/workbook.xml': workbook,
    'xl/_rels/workbook.xml.rels': workbookRels,
    'xl/worksheets/sheet1.xml': _sheetXml(rows),
  });
}

/// Rewrites an existing .xlsx with edited sheets: sheet XML is
/// regenerated from the edited values; the rest of the package
/// (including shared strings, now unused) is preserved.
Uint8List rewriteXlsxSheets(Uint8List originalBytes, List<XlsxSheet> sheets) {
  final archive = ZipDecoder().decodeBytes(originalBytes);
  final replacements = <String, String>{};
  for (var i = 0; i < sheets.length; i++) {
    replacements['xl/worksheets/sheet${i + 1}.xml'] = _sheetXml(sheets[i].rows);
  }
  return _rezip(archive, replacements);
}

/// Rows → CSV text (RFC-style quoting).
String rowsToCsv(List<List<String>> rows) {
  String cell(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  return rows.map((r) => r.map(cell).join(',')).join('\n');
}

/// CSV text → rows (handles quoted fields, escaped quotes, CRLF).
List<List<String>> csvToRows(String csv) {
  final rows = <List<String>>[];
  var row = <String>[];
  var field = StringBuffer();
  var inQuotes = false;
  final text = csv.replaceAll('\r\n', '\n');
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
    } else if (ch == '"') {
      inQuotes = true;
    } else if (ch == ',') {
      row.add(field.toString());
      field = StringBuffer();
    } else if (ch == '\n') {
      row.add(field.toString());
      field = StringBuffer();
      rows.add(row);
      row = <String>[];
    } else {
      field.write(ch);
    }
  }
  row.add(field.toString());
  rows.add(row);
  return rows.where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
}
