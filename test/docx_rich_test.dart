import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:paperpilot/services/docx_delta.dart';
import 'package:paperpilot/services/docx_rich.dart';
import 'package:paperpilot/services/file_readers.dart';

/// v1.8.0 — Word like Word: formatted docx opened, edited through
/// the Delta conversion the editor uses, saved, and re-opened.
/// Formatting must survive the whole round trip.
void main() {
  RichDoc sampleDoc() => RichDoc([
    DocParagraph(style: DocStyle.title, runs: [DocRun('Assignment Report')]),
    DocParagraph(style: DocStyle.heading1, runs: [DocRun('Introduction')]),
    DocParagraph(
      align: DocAlign.justify,
      runs: [
        DocRun('This is '),
        DocRun('bold', bold: true),
        DocRun(' and '),
        DocRun('italic', italic: true),
        DocRun(' and '),
        DocRun('underlined', underline: true),
        DocRun(' text.', sizePt: 14, colorArgb: 0xFFB8912F),
      ],
    ),
    DocParagraph(list: DocList.bullet, runs: [DocRun('First point')]),
    DocParagraph(list: DocList.bullet, runs: [DocRun('Second point')]),
    DocParagraph(list: DocList.ordered, runs: [DocRun('Step one')]),
    DocTable([
      [
        [
          DocParagraph(runs: [DocRun('Name', bold: true)]),
        ],
        [
          DocParagraph(runs: [DocRun('Marks', bold: true)]),
        ],
      ],
      [
        [
          DocParagraph(runs: [DocRun('Umar')]),
        ],
        [
          DocParagraph(runs: [DocRun('95')]),
        ],
      ],
    ]),
    DocImage(
      Uint8List.fromList(img.encodePng(img.Image(width: 6, height: 6))),
      'png',
    ),
    DocParagraph(align: DocAlign.center, runs: [DocRun('The end')]),
  ]);

  test('write -> parse keeps headings, runs, lists, table, image', () {
    final bytes = writeDocxRich(sampleDoc());
    // The plain-text reader (converter path) still reads it too.
    expect(docxToText(bytes), contains('Assignment Report'));

    final parsed = parseDocxRich(bytes);
    final paras = parsed.blocks.whereType<DocParagraph>().toList();
    expect(paras[0].style, DocStyle.title);
    expect(paras[0].text, 'Assignment Report');
    expect(paras[1].style, DocStyle.heading1);

    final body = paras[2];
    expect(body.align, DocAlign.justify);
    expect(body.runs.firstWhere((r) => r.text == 'bold').bold, isTrue);
    expect(body.runs.firstWhere((r) => r.text == 'italic').italic, isTrue);
    expect(
      body.runs.firstWhere((r) => r.text == 'underlined').underline,
      isTrue,
    );
    final last = body.runs.last;
    expect(last.sizePt, 14);
    expect(last.colorArgb, 0xFFB8912F);

    expect(paras[3].list, DocList.bullet);
    expect(paras[5].list, DocList.ordered);

    final table = parsed.blocks.whereType<DocTable>().single;
    expect(table.rows.length, 2);
    expect(table.rows[0][0].single.runs.single.bold, isTrue);
    expect(table.rows[1][0].single.text, 'Umar');
    expect(table.rows[1][1].single.text, '95');

    final image = parsed.blocks.whereType<DocImage>().single;
    expect(img.decodePng(image.bytes), isNotNull);

    expect(paras.last.align, DocAlign.center);
    expect(paras.last.text, 'The end');
  });

  test('open -> edit via Delta -> save -> re-open: formatting survives', () {
    final original = writeDocxRich(sampleDoc());
    final opened = parseDocxRich(original);
    final converted = richDocToDeltaOps(opened);

    // Simulate the editor: change a word, bold a new phrase,
    // add a heading at the end. Table/image embeds stay untouched.
    final ops = <Map<String, dynamic>>[
      for (final op in converted.ops) Map<String, dynamic>.from(op),
    ];
    for (final op in ops) {
      if (op['insert'] == 'First point') {
        op['insert'] = 'First point (edited)';
      }
    }
    ops.addAll([
      {
        'insert': 'Conclusion',
        'attributes': {'bold': true},
      },
      {
        'insert': '\n',
        'attributes': {'header': 2},
      },
    ]);

    final edited = deltaOpsToRichDoc(ops, converted.embeds);
    final saved = writeDocxRich(edited);
    final reopened = parseDocxRich(saved);

    final paras = reopened.blocks.whereType<DocParagraph>().toList();
    // Title edits as Heading 1 (documented editor behaviour).
    expect(paras[0].style, DocStyle.heading1);
    expect(paras[0].text, 'Assignment Report');
    expect(paras[1].style, DocStyle.heading1);
    expect(
      paras.any((p) => p.text == 'First point (edited)' && p.list != null),
      isTrue,
    );
    final conclusion = paras.lastWhere((p) => p.text == 'Conclusion');
    expect(conclusion.style, DocStyle.heading2);
    expect(conclusion.runs.single.bold, isTrue);

    // Table and image were preserved untouched through the edit.
    final table = reopened.blocks.whereType<DocTable>().single;
    expect(table.rows[1][0].single.text, 'Umar');
    expect(reopened.blocks.whereType<DocImage>(), hasLength(1));
  });

  test('deleting an embed in the editor removes only that block', () {
    final converted = richDocToDeltaOps(sampleDoc());
    final ops = converted.ops.where((op) => op['insert'] is! Map).toList();
    final edited = deltaOpsToRichDoc(ops, converted.embeds);
    expect(edited.blocks.whereType<DocTable>(), isEmpty);
    expect(edited.blocks.whereType<DocImage>(), isEmpty);
    expect(
      edited.blocks.whereType<DocParagraph>().any((p) => p.text == 'The end'),
      isTrue,
    );
  });

  test('corrupt docx fails with a human message', () {
    expect(
      () => parseDocxRich(Uint8List.fromList([9, 9, 9])),
      throwsA(predicate((e) => e.toString().contains('could not be read'))),
    );
  });
}
