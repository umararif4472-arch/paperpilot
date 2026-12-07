import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// On-device readers for the universal file opener (Phase A).
/// Office formats are zipped XML — these extract readable content
/// with free, offline parsing only. Viewing only: nothing here
/// writes back to the original formats (editing is a later phase).

class XlsxSheet {
  final String name;
  final List<List<String>> rows;
  const XlsxSheet({required this.name, required this.rows});
}

class PptxSlide {
  final String text;

  /// First embedded picture on the slide, if any.
  final Uint8List? imageBytes;
  const PptxSlide({required this.text, this.imageBytes});
}

Archive _unzip(Uint8List bytes) => ZipDecoder().decodeBytes(bytes);

String? _entryText(Archive archive, String name) {
  final file = archive.findFile(name);
  if (file == null) return null;
  return utf8.decode(file.content as List<int>, allowMalformed: true);
}

Uint8List? _entryBytes(Archive archive, String name) {
  final file = archive.findFile(name);
  if (file == null) return null;
  return Uint8List.fromList(file.content as List<int>);
}

/// All descendant elements with a local name, ignoring namespace
/// prefixes (w:t, a:t, plain t…).
Iterable<XmlElement> _all(XmlNode node, String localName) {
  return node.descendants.whereType<XmlElement>().where(
    (e) => e.name.local == localName,
  );
}

String _elementText(XmlElement element, String childLocalName) {
  return _all(element, childLocalName).map((e) => e.innerText).join();
}

/// Word .docx → readable plain text (paragraphs separated by blank
/// lines, tables flattened row by row).
String docxToText(Uint8List bytes) {
  final archive = _unzip(bytes);
  final xmlText = _entryText(archive, 'word/document.xml');
  if (xmlText == null) {
    throw Exception('This .docx has no readable document body.');
  }
  final doc = XmlDocument.parse(xmlText);
  final paragraphs = <String>[];
  for (final p in _all(doc, 'p')) {
    final text = _elementText(p, 't').trim();
    if (text.isNotEmpty) paragraphs.add(text);
  }
  if (paragraphs.isEmpty) {
    throw Exception('No readable text found in this .docx.');
  }
  return paragraphs.join('\n\n');
}

/// Excel .xlsx → sheets with rows of cell strings.
List<XlsxSheet> xlsxSheets(Uint8List bytes) {
  final archive = _unzip(bytes);

  // Shared strings table (most text cells point into it).
  final shared = <String>[];
  final sharedXml = _entryText(archive, 'xl/sharedStrings.xml');
  if (sharedXml != null) {
    final doc = XmlDocument.parse(sharedXml);
    for (final si in _all(doc, 'si')) {
      shared.add(_elementText(si, 't'));
    }
  }

  // Sheet names in workbook order.
  final names = <String>[];
  final workbookXml = _entryText(archive, 'xl/workbook.xml');
  if (workbookXml != null) {
    final doc = XmlDocument.parse(workbookXml);
    for (final sheet in _all(doc, 'sheet')) {
      names.add(sheet.getAttribute('name') ?? 'Sheet');
    }
  }

  // Sheet files sorted numerically (sheet1, sheet2, …).
  final sheetFiles =
      archive.files
          .where(
            (f) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(f.name),
          )
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  final sheets = <XlsxSheet>[];
  for (var i = 0; i < sheetFiles.length; i++) {
    final doc = XmlDocument.parse(
      utf8.decode(sheetFiles[i].content as List<int>, allowMalformed: true),
    );
    final rows = <List<String>>[];
    for (final row in _all(doc, 'row')) {
      final cells = <String>[];
      for (final c in _all(row, 'c')) {
        final type = c.getAttribute('t');
        var value = '';
        if (type == 's') {
          final indexText = _elementText(c, 'v');
          final index = int.tryParse(indexText);
          if (index != null && index >= 0 && index < shared.length) {
            value = shared[index];
          }
        } else if (type == 'inlineStr') {
          value = _elementText(c, 't');
        } else {
          value = _elementText(c, 'v');
        }
        cells.add(value);
      }
      if (cells.any((cell) => cell.trim().isNotEmpty)) rows.add(cells);
    }
    sheets.add(
      XlsxSheet(
        name: i < names.length ? names[i] : 'Sheet ${i + 1}',
        rows: rows,
      ),
    );
  }
  if (sheets.isEmpty) {
    throw Exception('No readable sheets found in this .xlsx.');
  }
  return sheets;
}

/// PowerPoint .pptx → slide texts (+ first picture per slide).
List<PptxSlide> pptxSlides(Uint8List bytes) {
  final archive = _unzip(bytes);
  final slideFiles =
      archive.files
          .where((f) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(f.name))
          .toList()
        ..sort((a, b) {
          int num(String name) =>
              int.parse(RegExp(r'(\d+)').firstMatch(name)!.group(1)!);
          return num(a.name).compareTo(num(b.name));
        });

  final slides = <PptxSlide>[];
  for (final file in slideFiles) {
    final doc = XmlDocument.parse(
      utf8.decode(file.content as List<int>, allowMalformed: true),
    );
    final paragraphs = <String>[];
    for (final p in _all(doc, 'p')) {
      final text = _elementText(p, 't').trim();
      if (text.isNotEmpty) paragraphs.add(text);
    }

    // First picture: follow the slide's relationships to ppt/media.
    Uint8List? image;
    final slideName = file.name.split('/').last;
    final relsXml = _entryText(archive, 'ppt/slides/_rels/$slideName.rels');
    if (relsXml != null) {
      final rels = XmlDocument.parse(relsXml);
      for (final rel in rels.descendants.whereType<XmlElement>()) {
        final target = rel.getAttribute('Target') ?? '';
        if (target.contains('media/')) {
          final mediaName = target.split('/').last;
          image = _entryBytes(archive, 'ppt/media/$mediaName');
          if (image != null) break;
        }
      }
    }
    slides.add(PptxSlide(text: paragraphs.join('\n'), imageBytes: image));
  }
  if (slides.isEmpty) {
    throw Exception('No readable slides found in this .pptx.');
  }
  return slides;
}

/// Plain-text family (.txt/.md/.csv/.json) → decoded text.
String decodeTextFile(Uint8List bytes) {
  return utf8.decode(bytes, allowMalformed: true);
}
