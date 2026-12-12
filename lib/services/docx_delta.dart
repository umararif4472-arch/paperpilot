import 'docx_rich.dart';

/// Conversion between the formatted Word model and the rich-text
/// editor's Delta ops (plain JSON, so it is unit-testable without
/// the editor widget).
///
/// Paragraphs become styled text + a newline carrying the block
/// attributes (header / list / align / indent). Tables and images
/// become embed ops keyed into [embeds] — they render read-only in
/// the editor and are re-inserted untouched on save, so editing
/// text never silently drops them. A Title paragraph edits as
/// Heading 1 (the editor has no Title style; the viewer keeps it).
({List<Map<String, dynamic>> ops, Map<String, DocBlock> embeds})
richDocToDeltaOps(RichDoc doc) {
  final ops = <Map<String, dynamic>>[];
  final embeds = <String, DocBlock>{};
  var embedCount = 0;

  for (final block in doc.blocks) {
    switch (block) {
      case DocParagraph p:
        for (final run in p.runs) {
          if (run.text.isEmpty) continue;
          final attrs = <String, dynamic>{};
          if (run.bold) attrs['bold'] = true;
          if (run.italic) attrs['italic'] = true;
          if (run.underline) attrs['underline'] = true;
          if (run.sizePt != null) {
            attrs['size'] = run.sizePt!.toStringAsFixed(0);
          }
          if (run.colorArgb != null) {
            attrs['color'] =
                '#${(run.colorArgb! & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
          }
          ops.add({
            'insert': run.text,
            if (attrs.isNotEmpty) 'attributes': attrs,
          });
        }
        final blockAttrs = <String, dynamic>{};
        final header = switch (p.style) {
          DocStyle.title || DocStyle.heading1 => 1,
          DocStyle.heading2 => 2,
          DocStyle.heading3 => 3,
          DocStyle.normal || DocStyle.subtitle => null,
        };
        if (header != null) blockAttrs['header'] = header;
        if (p.list != null) {
          blockAttrs['list'] = p.list == DocList.bullet ? 'bullet' : 'ordered';
          if (p.listLevel > 0) blockAttrs['indent'] = p.listLevel;
        }
        final align = switch (p.align) {
          DocAlign.center => 'center',
          DocAlign.right => 'right',
          DocAlign.justify => 'justify',
          DocAlign.left => null,
        };
        if (align != null) blockAttrs['align'] = align;
        ops.add({
          'insert': '\n',
          if (blockAttrs.isNotEmpty) 'attributes': blockAttrs,
        });
      case DocTable _ || DocImage _:
        embedCount++;
        final id = 'embed$embedCount';
        embeds[id] = block;
        ops.add({
          'insert': {block is DocTable ? 'pp-table' : 'pp-image': id},
        });
        ops.add({'insert': '\n'});
    }
  }
  if (ops.isEmpty) ops.add({'insert': '\n'});
  return (ops: ops, embeds: embeds);
}

/// Rebuild the Word model from edited Delta ops. Embed blocks are
/// restored from [embeds] by id; an embed the user deleted simply
/// does not come back (that is their edit, not silent loss).
RichDoc deltaOpsToRichDoc(List<dynamic> ops, Map<String, DocBlock> embeds) {
  final blocks = <DocBlock>[];
  var current = DocParagraph();

  void flush(Map<String, dynamic>? blockAttrs) {
    final attrs = blockAttrs ?? const {};
    current.style = switch (attrs['header']) {
      1 => DocStyle.heading1,
      2 => DocStyle.heading2,
      3 => DocStyle.heading3,
      _ => DocStyle.normal,
    };
    current.list = switch (attrs['list']) {
      'bullet' => DocList.bullet,
      'ordered' => DocList.ordered,
      _ => null,
    };
    current.listLevel = (attrs['indent'] as num?)?.toInt() ?? 0;
    current.align = switch (attrs['align']) {
      'center' => DocAlign.center,
      'right' => DocAlign.right,
      'justify' => DocAlign.justify,
      _ => DocAlign.left,
    };
    blocks.add(current);
    current = DocParagraph();
  }

  for (final raw in ops) {
    final op = Map<String, dynamic>.from(raw as Map);
    final insert = op['insert'];
    final attrs = op['attributes'] == null
        ? null
        : Map<String, dynamic>.from(op['attributes'] as Map);
    if (insert is Map) {
      // Embed: flush any pending text first, then the block.
      if (current.runs.isNotEmpty) flush(null);
      final id = insert.values.firstOrNull?.toString();
      final block = id == null ? null : embeds[id];
      if (block != null) blocks.add(block);
      continue;
    }
    if (insert is! String) continue;
    // A text insert may contain newlines: each closes a paragraph
    // with this op's block attributes.
    final parts = insert.split('\n');
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isNotEmpty) {
        current.runs.add(_runFromAttrs(parts[i], attrs));
      }
      if (i < parts.length - 1) flush(attrs);
    }
  }
  if (current.runs.isNotEmpty) flush(null);
  // Drop a trailing empty paragraph the editor always adds.
  if (blocks.isNotEmpty &&
      blocks.last is DocParagraph &&
      (blocks.last as DocParagraph).text.isEmpty &&
      blocks.length > 1) {
    blocks.removeLast();
  }
  return RichDoc(blocks);
}

DocRun _runFromAttrs(String text, Map<String, dynamic>? attrs) {
  final run = DocRun(text);
  if (attrs == null) return run;
  run.bold = attrs['bold'] == true;
  run.italic = attrs['italic'] == true;
  run.underline = attrs['underline'] == true;
  final size = attrs['size'];
  if (size is num) run.sizePt = size.toDouble();
  if (size is String) run.sizePt = double.tryParse(size);
  final color = attrs['color'];
  if (color is String && color.startsWith('#') && color.length == 7) {
    final rgb = int.tryParse(color.substring(1), radix: 16);
    if (rgb != null) run.colorArgb = 0xFF000000 | rgb;
  }
  return run;
}
