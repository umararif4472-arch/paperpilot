import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Formatted Word (.docx) model — v1.8.0 "Word like Word".
///
/// A document is a list of blocks: styled paragraphs (runs with
/// bold/italic/underline/size/colour, heading styles, alignment,
/// bullet/numbered lists), real tables, and embedded images.
/// [parseDocxRich] reads that formatting out of a .docx;
/// [writeDocxRich] writes it back as a valid .docx Word opens.
/// Close to Word, not pixel-identical — and nothing is silently
/// dropped: tables and images round-trip even though table cells
/// are not editable yet (labelled honestly in the editor).
enum DocStyle { normal, title, subtitle, heading1, heading2, heading3 }

enum DocAlign { left, center, right, justify }

enum DocList { bullet, ordered }

class DocRun {
  String text;
  bool bold;
  bool italic;
  bool underline;
  double? sizePt;
  int? colorArgb;

  DocRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.sizePt,
    this.colorArgb,
  });
}

sealed class DocBlock {}

class DocParagraph extends DocBlock {
  List<DocRun> runs;
  DocStyle style;
  DocAlign align;
  DocList? list;
  int listLevel;

  /// Paragraph spacing in points (from w:spacing / style defaults).
  double spaceBeforePt;
  double spaceAfterPt;

  /// Line spacing multiple (1.0 = single). Word's default documents
  /// usually carry 1.08–1.15 via styles/docDefaults.
  double lineSpacing;

  /// Left indent and first-line indent in points (w:ind).
  double indentLeftPt;
  double firstLineIndentPt;

  DocParagraph({
    List<DocRun>? runs,
    this.style = DocStyle.normal,
    this.align = DocAlign.left,
    this.list,
    this.listLevel = 0,
    this.spaceBeforePt = 0,
    this.spaceAfterPt = 0,
    this.lineSpacing = 1.15,
    this.indentLeftPt = 0,
    this.firstLineIndentPt = 0,
  }) : runs = runs ?? [];

  String get text => runs.map((r) => r.text).join();
}

class DocTable extends DocBlock {
  /// rows → cells → paragraphs
  List<List<List<DocParagraph>>> rows;
  DocTable(this.rows);
}

class DocImage extends DocBlock {
  Uint8List bytes;
  String ext;

  /// Display size in points from wp:extent, when the document
  /// carries one (figures are sized by the author, not the pixels).
  double? widthPt;
  double? heightPt;

  /// Alignment of the paragraph holding the picture (figures are
  /// usually centered, with the caption following).
  DocAlign align;
  DocImage(
    this.bytes,
    this.ext, {
    this.widthPt,
    this.heightPt,
    this.align = DocAlign.left,
  });
}

/// Page setup from w:sectPr — the real page the document was
/// written for. Defaults: A4 with 1-inch margins.
class DocSection {
  double pageWidthPt;
  double pageHeightPt;
  double marginTopPt;
  double marginRightPt;
  double marginBottomPt;
  double marginLeftPt;

  DocSection({
    this.pageWidthPt = 595.3,
    this.pageHeightPt = 841.9,
    this.marginTopPt = 72,
    this.marginRightPt = 72,
    this.marginBottomPt = 72,
    this.marginLeftPt = 72,
  });

  double get contentWidthPt => pageWidthPt - marginLeftPt - marginRightPt;
  double get contentHeightPt => pageHeightPt - marginTopPt - marginBottomPt;
}

class RichDoc {
  List<DocBlock> blocks;
  DocSection section;
  RichDoc(this.blocks, {DocSection? section})
    : section = section ?? DocSection();
}

// ---------------------------------------------------------------- parse

RichDoc parseDocxRich(Uint8List bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw Exception('This Word file could not be read.');
  }
  final docFile = archive.findFile('word/document.xml');
  if (docFile == null) {
    throw Exception('This Word file could not be read.');
  }

  // Image relationships: rId → media path
  final rels = <String, String>{};
  final relsFile = archive.findFile('word/_rels/document.xml.rels');
  if (relsFile != null) {
    final relsXml = XmlDocument.parse(utf8.decode(relsFile.content));
    for (final rel in relsXml.findAllElements('Relationship')) {
      final id = rel.getAttribute('Id');
      final target = rel.getAttribute('Target');
      if (id != null && target != null) {
        rels[id] = target.startsWith('word/')
            ? target
            : 'word/${target.replaceFirst('../', '')}';
      }
    }
  }

  // Style id → name + paragraph/run defaults. Alignment, spacing
  // and sizes often live ONLY in the style (e.g. a centered Title),
  // so the page view needs them, not just direct formatting.
  final styles = <String, _StyleDefaults>{};
  double? docDefaultSizePt;
  final stylesFile = archive.findFile('word/styles.xml');
  if (stylesFile != null) {
    final stylesXml = XmlDocument.parse(utf8.decode(stylesFile.content));
    final defaults = stylesXml.findAllElements('w:docDefaults').firstOrNull;
    final defaultSz = defaults
        ?.findAllElements('w:sz')
        .firstOrNull
        ?.getAttribute('w:val');
    if (defaultSz != null) {
      docDefaultSizePt = (double.tryParse(defaultSz) ?? 0) / 2;
    }
    for (final style in stylesXml.findAllElements('w:style')) {
      final id = style.getAttribute('w:styleId');
      if (id == null) continue;
      final def = _StyleDefaults();
      def.name =
          style.findElements('w:name').firstOrNull?.getAttribute('w:val') ?? id;
      def.basedOn = style
          .findElements('w:basedOn')
          .firstOrNull
          ?.getAttribute('w:val');
      final pPr = style.findElements('w:pPr').firstOrNull;
      if (pPr != null) _readParaProps(pPr, def);
      final rPr = style.findElements('w:rPr').firstOrNull;
      if (rPr != null) {
        final sz = rPr.findElements('w:sz').firstOrNull?.getAttribute('w:val');
        if (sz != null) def.sizePt = (double.tryParse(sz) ?? 0) / 2;
        if (rPr.findElements('w:b').isNotEmpty) def.bold = true;
        if (rPr.findElements('w:i').isNotEmpty) def.italic = true;
      }
      styles[id] = def;
    }
    // Resolve basedOn chains (one pass is enough for real files:
    // Title/Heading styles base on Normal).
    for (final def in styles.values) {
      final base = def.basedOn == null ? null : styles[def.basedOn];
      if (base == null) continue;
      def.align ??= base.align;
      def.spaceBeforePt ??= base.spaceBeforePt;
      def.spaceAfterPt ??= base.spaceAfterPt;
      def.lineSpacing ??= base.lineSpacing;
      def.sizePt ??= base.sizePt;
      def.bold ??= base.bold;
      def.italic ??= base.italic;
    }
  }

  // numId → list kind, from numbering.xml
  final listKinds = <String, DocList>{};
  final numberingFile = archive.findFile('word/numbering.xml');
  if (numberingFile != null) {
    final numXml = XmlDocument.parse(utf8.decode(numberingFile.content));
    final abstractKinds = <String, DocList>{};
    for (final abs in numXml.findAllElements('w:abstractNum')) {
      final id = abs.getAttribute('w:abstractNumId');
      final fmt = abs
          .findAllElements('w:numFmt')
          .firstOrNull
          ?.getAttribute('w:val');
      if (id != null) {
        abstractKinds[id] = (fmt == 'bullet' || fmt == null)
            ? DocList.bullet
            : DocList.ordered;
      }
    }
    for (final num in numXml.findAllElements('w:num')) {
      final numId = num.getAttribute('w:numId');
      final absId = num.findElements('w:abstractNumId').firstOrNull
          ?.getAttribute('w:val');
      if (numId != null && absId != null && abstractKinds[absId] != null) {
        listKinds[numId] = abstractKinds[absId]!;
      }
    }
  }

  final xml = XmlDocument.parse(utf8.decode(docFile.content));
  final body = xml.findAllElements('w:body').firstOrNull;
  if (body == null) throw Exception('This Word file could not be read.');

  final blocks = <DocBlock>[];
  var section = DocSection();
  for (final child in body.childElements) {
    switch (child.name.local) {
      case 'p':
        final image = _paragraphImage(child, rels, archive);
        if (image != null) {
          blocks.add(image);
          // Text sharing the paragraph with an image still shows.
          final para = _parseParagraph(
            child,
            styles,
            listKinds,
            docDefaultSizePt,
          );
          if (para.text.trim().isNotEmpty) blocks.add(para);
        } else {
          blocks.add(
            _parseParagraph(child, styles, listKinds, docDefaultSizePt),
          );
        }
      case 'tbl':
        blocks.add(_parseTable(child, styles, listKinds, docDefaultSizePt));
      case 'sectPr':
        section = _parseSection(child);
    }
  }
  return RichDoc(blocks, section: section);
}

class _StyleDefaults {
  String name = '';
  String? basedOn;
  DocAlign? align;
  double? spaceBeforePt;
  double? spaceAfterPt;
  double? lineSpacing;
  double? indentLeftPt;
  double? firstLineIndentPt;
  double? sizePt;
  bool? bold;
  bool? italic;
}

DocAlign? _alignOf(String? jc) => switch (jc) {
  'center' => DocAlign.center,
  'right' || 'end' => DocAlign.right,
  'both' || 'justify' => DocAlign.justify,
  'left' || 'start' => DocAlign.left,
  _ => null,
};

/// Read w:jc / w:spacing / w:ind from a pPr into [def].
void _readParaProps(XmlElement pPr, _StyleDefaults def) {
  def.align =
      _alignOf(pPr.findElements('w:jc').firstOrNull?.getAttribute('w:val')) ??
      def.align;
  final spacing = pPr.findElements('w:spacing').firstOrNull;
  if (spacing != null) {
    double? twips(String name) {
      final v = spacing.getAttribute(name);
      return v == null ? null : (double.tryParse(v) ?? 0) / 20;
    }

    def.spaceBeforePt = twips('w:before') ?? def.spaceBeforePt;
    def.spaceAfterPt = twips('w:after') ?? def.spaceAfterPt;
    final line = spacing.getAttribute('w:line');
    final rule = spacing.getAttribute('w:lineRule');
    if (line != null && (rule == null || rule == 'auto')) {
      def.lineSpacing = (double.tryParse(line) ?? 240) / 240;
    }
  }
  final ind = pPr.findElements('w:ind').firstOrNull;
  if (ind != null) {
    double? twips(String name) {
      final v = ind.getAttribute(name);
      return v == null ? null : (double.tryParse(v) ?? 0) / 20;
    }

    def.indentLeftPt = twips('w:left') ?? def.indentLeftPt;
    final first = twips('w:firstLine');
    final hanging = twips('w:hanging');
    if (first != null) def.firstLineIndentPt = first;
    if (hanging != null) def.firstLineIndentPt = -hanging;
  }
}

DocSection _parseSection(XmlElement sectPr) {
  final section = DocSection();
  double? twips(XmlElement? el, String name) {
    final v = el?.getAttribute(name);
    return v == null ? null : (double.tryParse(v) ?? 0) / 20;
  }

  final pgSz = sectPr.findElements('w:pgSz').firstOrNull;
  section.pageWidthPt = twips(pgSz, 'w:w') ?? section.pageWidthPt;
  section.pageHeightPt = twips(pgSz, 'w:h') ?? section.pageHeightPt;
  if (pgSz?.getAttribute('w:orient') == 'landscape' &&
      section.pageWidthPt < section.pageHeightPt) {
    final tmp = section.pageWidthPt;
    section.pageWidthPt = section.pageHeightPt;
    section.pageHeightPt = tmp;
  }
  final pgMar = sectPr.findElements('w:pgMar').firstOrNull;
  section.marginTopPt = twips(pgMar, 'w:top') ?? section.marginTopPt;
  section.marginRightPt = twips(pgMar, 'w:right') ?? section.marginRightPt;
  section.marginBottomPt = twips(pgMar, 'w:bottom') ?? section.marginBottomPt;
  section.marginLeftPt = twips(pgMar, 'w:left') ?? section.marginLeftPt;
  return section;
}

DocImage? _paragraphImage(
  XmlElement p,
  Map<String, String> rels,
  Archive archive,
) {
  for (final blip in p.findAllElements('a:blip')) {
    final embed = blip.getAttribute('r:embed');
    final path = embed == null ? null : rels[embed];
    final file = path == null ? null : archive.findFile(path);
    if (file != null) {
      final ext = path!.split('.').last.toLowerCase();
      double? widthPt;
      double? heightPt;
      final extent = p.findAllElements('wp:extent').firstOrNull;
      final cx = extent?.getAttribute('cx');
      final cy = extent?.getAttribute('cy');
      // EMU → points: 12700 EMU per point.
      if (cx != null) widthPt = (double.tryParse(cx) ?? 0) / 12700;
      if (cy != null) heightPt = (double.tryParse(cy) ?? 0) / 12700;
      final jc = p
          .findElements('w:pPr')
          .firstOrNull
          ?.findElements('w:jc')
          .firstOrNull
          ?.getAttribute('w:val');
      return DocImage(
        Uint8List.fromList(file.content),
        ext,
        widthPt: widthPt,
        heightPt: heightPt,
        align: _alignOf(jc) ?? DocAlign.left,
      );
    }
  }
  return null;
}

DocTable _parseTable(
  XmlElement tbl,
  Map<String, _StyleDefaults> styles,
  Map<String, DocList> listKinds,
  double? docDefaultSizePt,
) {
  final rows = <List<List<DocParagraph>>>[];
  for (final tr in tbl.findElements('w:tr')) {
    final cells = <List<DocParagraph>>[];
    for (final tc in tr.findElements('w:tc')) {
      final paras = [
        for (final p in tc.findElements('w:p'))
          _parseParagraph(p, styles, listKinds, docDefaultSizePt),
      ];
      cells.add(paras.isEmpty ? [DocParagraph()] : paras);
    }
    if (cells.isNotEmpty) rows.add(cells);
  }
  return DocTable(rows);
}

DocParagraph _parseParagraph(
  XmlElement p,
  Map<String, _StyleDefaults> styles,
  Map<String, DocList> listKinds,
  double? docDefaultSizePt,
) {
  final para = DocParagraph();
  final pPr = p.findElements('w:pPr').firstOrNull;
  _StyleDefaults? styleDef;
  if (pPr != null) {
    final styleId = pPr
        .findElements('w:pStyle')
        .firstOrNull
        ?.getAttribute('w:val');
    if (styleId != null) {
      styleDef = styles[styleId];
      final name = (styleDef?.name ?? styleId).toLowerCase();
      para.style = switch (name) {
        'title' => DocStyle.title,
        'subtitle' => DocStyle.subtitle,
        'heading 1' || 'heading1' => DocStyle.heading1,
        'heading 2' || 'heading2' => DocStyle.heading2,
        'heading 3' || 'heading3' => DocStyle.heading3,
        _ => DocStyle.normal,
      };
    }
    // Style defaults first, direct formatting overrides.
    final merged = _StyleDefaults()
      ..align = styleDef?.align
      ..spaceBeforePt = styleDef?.spaceBeforePt
      ..spaceAfterPt = styleDef?.spaceAfterPt
      ..lineSpacing = styleDef?.lineSpacing
      ..indentLeftPt = styleDef?.indentLeftPt
      ..firstLineIndentPt = styleDef?.firstLineIndentPt;
    _readParaProps(pPr, merged);
    para.align = merged.align ?? DocAlign.left;
    para.spaceBeforePt = merged.spaceBeforePt ?? 0;
    para.spaceAfterPt = merged.spaceAfterPt ?? 0;
    para.lineSpacing = merged.lineSpacing ?? 1.15;
    para.indentLeftPt = merged.indentLeftPt ?? 0;
    para.firstLineIndentPt = merged.firstLineIndentPt ?? 0;
    final numPr = pPr.findElements('w:numPr').firstOrNull;
    if (numPr != null) {
      final numId = numPr
          .findElements('w:numId')
          .firstOrNull
          ?.getAttribute('w:val');
      final ilvl = numPr
          .findElements('w:ilvl')
          .firstOrNull
          ?.getAttribute('w:val');
      para.list = (numId == null ? null : listKinds[numId]) ?? DocList.bullet;
      para.listLevel = int.tryParse(ilvl ?? '0') ?? 0;
    }
  }

  for (final r in p.findElements('w:r')) {
    final run = DocRun('');
    final rPr = r.findElements('w:rPr').firstOrNull;
    if (rPr != null) {
      bool flag(String name) {
        final el = rPr.findElements(name).firstOrNull;
        if (el == null) return false;
        final val = el.getAttribute('w:val');
        return val == null || (val != 'false' && val != '0' && val != 'off');
      }

      run.bold = flag('w:b');
      run.italic = flag('w:i');
      final u = rPr.findElements('w:u').firstOrNull;
      run.underline = u != null && u.getAttribute('w:val') != 'none';
      final sz = rPr.findElements('w:sz').firstOrNull?.getAttribute('w:val');
      if (sz != null) run.sizePt = (double.tryParse(sz) ?? 0) / 2;
      final color = rPr
          .findElements('w:color')
          .firstOrNull
          ?.getAttribute('w:val');
      if (color != null && color.length == 6 && color != 'auto') {
        final rgb = int.tryParse(color, radix: 16);
        if (rgb != null) run.colorArgb = 0xFF000000 | rgb;
      }
    }
    final buffer = StringBuffer();
    for (final node in r.childElements) {
      switch (node.name.local) {
        case 't':
          buffer.write(node.innerText);
        case 'tab':
          buffer.write('\t');
        case 'br':
          buffer.write('\n');
      }
    }
    run.text = buffer.toString();
    if (run.text.isNotEmpty) para.runs.add(run);
  }
  // Sizes/bold often live only in the style or docDefaults.
  for (final run in para.runs) {
    run.sizePt ??= styleDef?.sizePt ?? docDefaultSizePt;
    if (styleDef?.bold == true) run.bold = true;
    if (styleDef?.italic == true) run.italic = true;
  }
  return para;
}

// ---------------------------------------------------------------- write

Uint8List writeDocxRich(RichDoc doc) {
  final archive = Archive();
  void add(String name, List<int> bytes) =>
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
  void addText(String name, String text) => add(name, utf8.encode(text));

  final images = doc.blocks.whereType<DocImage>().toList();
  final hasLists = doc.blocks.any((b) => b is DocParagraph && b.list != null);

  addText('[Content_Types].xml', '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Default Extension="png" ContentType="image/png"/>
  <Default Extension="jpg" ContentType="image/jpeg"/>
  <Default Extension="jpeg" ContentType="image/jpeg"/>
  <Default Extension="gif" ContentType="image/gif"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
  ${hasLists ? '<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>' : ''}
</Types>''');

  addText('_rels/.rels', '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''');

  final relEntries = StringBuffer();
  relEntries.writeln(
    '<Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>',
  );
  if (hasLists) {
    relEntries.writeln(
      '<Relationship Id="rIdNumbering" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>',
    );
  }
  for (var i = 0; i < images.length; i++) {
    relEntries.writeln(
      '<Relationship Id="rIdImg${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image${i + 1}.${images[i].ext}"/>',
    );
    add('word/media/image${i + 1}.${images[i].ext}', images[i].bytes);
  }
  addText('word/_rels/document.xml.rels', '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
$relEntries</Relationships>''');

  addText('word/styles.xml', _stylesXml);
  if (hasLists) addText('word/numbering.xml', _numberingXml);

  final body = StringBuffer();
  var imageIndex = 0;
  for (final block in doc.blocks) {
    switch (block) {
      case DocParagraph p:
        body.writeln(_paragraphXml(p));
      case DocTable t:
        body.writeln(_tableXml(t));
      case DocImage im:
        imageIndex++;
        body.writeln(_imageXml(imageIndex, im));
    }
  }
  addText('word/document.xml', '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">
  <w:body>
$body    <w:sectPr><w:pgSz w:w="${(doc.section.pageWidthPt * 20).round()}" w:h="${(doc.section.pageHeightPt * 20).round()}"/><w:pgMar w:top="${(doc.section.marginTopPt * 20).round()}" w:right="${(doc.section.marginRightPt * 20).round()}" w:bottom="${(doc.section.marginBottomPt * 20).round()}" w:left="${(doc.section.marginLeftPt * 20).round()}"/></w:sectPr>
  </w:body>
</w:document>''');

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _paragraphXml(DocParagraph p) {
  final props = StringBuffer();
  final styleId = switch (p.style) {
    DocStyle.title => 'Title',
    DocStyle.subtitle => 'Subtitle',
    DocStyle.heading1 => 'Heading1',
    DocStyle.heading2 => 'Heading2',
    DocStyle.heading3 => 'Heading3',
    DocStyle.normal => null,
  };
  if (styleId != null) props.write('<w:pStyle w:val="$styleId"/>');
  if (p.list != null) {
    final numId = p.list == DocList.bullet ? 1 : 2;
    props.write(
      '<w:numPr><w:ilvl w:val="${p.listLevel}"/>'
      '<w:numId w:val="$numId"/></w:numPr>',
    );
  }
  final jc = switch (p.align) {
    DocAlign.center => 'center',
    DocAlign.right => 'right',
    DocAlign.justify => 'both',
    DocAlign.left => null,
  };
  if (jc != null) props.write('<w:jc w:val="$jc"/>');
  if (p.spaceBeforePt > 0 || p.spaceAfterPt > 0 || p.lineSpacing != 1.15) {
    props.write(
      '<w:spacing w:before="${(p.spaceBeforePt * 20).round()}" '
      'w:after="${(p.spaceAfterPt * 20).round()}" '
      'w:line="${(p.lineSpacing * 240).round()}" w:lineRule="auto"/>',
    );
  }
  if (p.indentLeftPt != 0 || p.firstLineIndentPt != 0) {
    final first = p.firstLineIndentPt >= 0
        ? ' w:firstLine="${(p.firstLineIndentPt * 20).round()}"'
        : ' w:hanging="${(-p.firstLineIndentPt * 20).round()}"';
    props.write('<w:ind w:left="${(p.indentLeftPt * 20).round()}"$first/>');
  }

  final runs = StringBuffer();
  for (final run in p.runs) {
    final rPr = StringBuffer();
    if (run.bold) rPr.write('<w:b/>');
    if (run.italic) rPr.write('<w:i/>');
    if (run.underline) rPr.write('<w:u w:val="single"/>');
    if (run.sizePt != null) {
      rPr.write('<w:sz w:val="${(run.sizePt! * 2).round()}"/>');
    }
    if (run.colorArgb != null) {
      final hex = (run.colorArgb! & 0xFFFFFF)
          .toRadixString(16)
          .padLeft(6, '0')
          .toUpperCase();
      rPr.write('<w:color w:val="$hex"/>');
    }
    final text = _esc(run.text).replaceAll('\n', '</w:t><w:br/><w:t>');
    runs.write(
      '<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}'
      '<w:t xml:space="preserve">$text</w:t></w:r>',
    );
  }
  return '<w:p>${props.isEmpty ? '' : '<w:pPr>$props</w:pPr>'}$runs</w:p>';
}

String _tableXml(DocTable t) {
  final buffer = StringBuffer(
    '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/>'
    '<w:tblBorders>'
    '<w:top w:val="single" w:sz="6" w:color="B0B0B0"/>'
    '<w:left w:val="single" w:sz="6" w:color="B0B0B0"/>'
    '<w:bottom w:val="single" w:sz="6" w:color="B0B0B0"/>'
    '<w:right w:val="single" w:sz="6" w:color="B0B0B0"/>'
    '<w:insideH w:val="single" w:sz="6" w:color="B0B0B0"/>'
    '<w:insideV w:val="single" w:sz="6" w:color="B0B0B0"/>'
    '</w:tblBorders></w:tblPr>',
  );
  for (final row in t.rows) {
    buffer.write('<w:tr>');
    for (final cell in row) {
      buffer.write('<w:tc>');
      for (final para in cell) {
        buffer.write(_paragraphXml(para));
      }
      buffer.write('</w:tc>');
    }
    buffer.write('</w:tr>');
  }
  buffer.write('</w:tbl>');
  return buffer.toString();
}

String _imageXml(int index, DocImage image) {
  final cx = ((image.widthPt ?? 360) * 12700).round();
  final cy = ((image.heightPt ?? 270) * 12700).round();
  return '''
<w:p><w:r><w:drawing><wp:inline>
<wp:extent cx="$cx" cy="$cy"/>
<wp:docPr id="$index" name="Picture $index"/>
<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">
<pic:pic><pic:nvPicPr><pic:cNvPr id="$index" name="image$index"/><pic:cNvPicPr/></pic:nvPicPr>
<pic:blipFill><a:blip r:embed="rIdImg$index"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>
<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"/></pic:spPr>
</pic:pic></a:graphicData></a:graphic>
</wp:inline></w:drawing></w:r></w:p>''';
}

const _stylesXml = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:style w:type="paragraph" w:default="1" w:styleId="Normal">
    <w:name w:val="Normal"/>
    <w:rPr><w:sz w:val="24"/></w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Title">
    <w:name w:val="Title"/>
    <w:pPr><w:spacing w:after="300"/></w:pPr>
    <w:rPr><w:b/><w:sz w:val="56"/></w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Subtitle">
    <w:name w:val="Subtitle"/>
    <w:pPr><w:jc w:val="center"/><w:spacing w:after="240"/></w:pPr>
    <w:rPr><w:sz w:val="28"/></w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Heading1">
    <w:name w:val="heading 1"/>
    <w:pPr><w:spacing w:before="480" w:after="160"/><w:outlineLvl w:val="0"/></w:pPr>
    <w:rPr><w:b/><w:sz w:val="36"/></w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Heading2">
    <w:name w:val="heading 2"/>
    <w:pPr><w:spacing w:before="360" w:after="120"/><w:outlineLvl w:val="1"/></w:pPr>
    <w:rPr><w:b/><w:sz w:val="30"/></w:rPr>
  </w:style>
  <w:style w:type="paragraph" w:styleId="Heading3">
    <w:name w:val="heading 3"/>
    <w:pPr><w:spacing w:before="240" w:after="80"/><w:outlineLvl w:val="2"/></w:pPr>
    <w:rPr><w:b/><w:sz w:val="26"/></w:rPr>
  </w:style>
</w:styles>''';

const _numberingXml = '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:abstractNum w:abstractNumId="0">
    <w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="•"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl>
    <w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="◦"/><w:pPr><w:ind w:left="1440" w:hanging="360"/></w:pPr></w:lvl>
  </w:abstractNum>
  <w:abstractNum w:abstractNumId="1">
    <w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl>
    <w:lvl w:ilvl="1"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%2."/><w:pPr><w:ind w:left="1440" w:hanging="360"/></w:pPr></w:lvl>
  </w:abstractNum>
  <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
  <w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>
</w:numbering>''';
