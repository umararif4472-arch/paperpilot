import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:paperpilot/features/viewer/docx_page_view.dart';
import 'package:paperpilot/features/viewer/docx_pagination.dart';
import 'package:paperpilot/services/docx_rich.dart';

/// v1.9.0 WPS-grade page view: a document shaped like Umar's
/// (centered title/subtitle, justified body, numbered headings,
/// wide figure + caption, bullets, table) must paginate into
/// real A4 pages with the document's margins and layout intact.
RichDoc fixtureDoc() {
  final body =
      'This simulator demonstrates how an AI driven cyber attack '
      'unfolds against a defended network and how the defence '
      'responds at each stage of the kill chain. The system '
      'combines traffic generation, anomaly detection and an '
      'automated response engine so students can observe both '
      'sides of the exchange in a safe, repeatable environment. ';
  return RichDoc([
    DocParagraph(
      style: DocStyle.title,
      align: DocAlign.center,
      spaceAfterPt: 6,
      runs: [
        DocRun('AI Cyber Attack & Defense Simulator', bold: true, sizePt: 22),
      ],
    ),
    DocParagraph(
      style: DocStyle.subtitle,
      align: DocAlign.center,
      spaceAfterPt: 18,
      runs: [DocRun('Complete Working Report', sizePt: 14)],
    ),
    DocParagraph(
      style: DocStyle.heading1,
      spaceBeforePt: 14,
      spaceAfterPt: 6,
      runs: [DocRun('1. Introduction', bold: true, sizePt: 16)],
    ),
    for (var i = 0; i < 6; i++)
      DocParagraph(
        align: DocAlign.justify,
        spaceAfterPt: 8,
        runs: [DocRun(body * 2, sizePt: 12)],
      ),
    DocParagraph(
      style: DocStyle.heading1,
      spaceBeforePt: 14,
      spaceAfterPt: 6,
      runs: [DocRun('2. System Architecture', bold: true, sizePt: 16)],
    ),
    DocImage(
      Uint8List.fromList(img.encodePng(img.Image(width: 800, height: 450))),
      'png',
      widthPt: 420,
      heightPt: 236,
      align: DocAlign.center,
    ),
    DocParagraph(
      align: DocAlign.center,
      spaceBeforePt: 4,
      spaceAfterPt: 12,
      runs: [
        DocRun(
          'Figure 1: Overall architecture of the simulator',
          italic: true,
          sizePt: 10,
        ),
      ],
    ),
    DocParagraph(
      style: DocStyle.heading2,
      spaceBeforePt: 12,
      spaceAfterPt: 6,
      runs: [DocRun('2.1 Key Features', bold: true, sizePt: 13)],
    ),
    for (final feature in [
      'Real-time attack traffic generation',
      'Machine learning based anomaly detection',
      'Automated firewall rule response',
      'Live dashboard with alerts and logs',
    ])
      DocParagraph(
        list: DocList.bullet,
        spaceAfterPt: 2,
        runs: [DocRun(feature, sizePt: 12)],
      ),
    DocTable([
      [
        [
          DocParagraph(runs: [DocRun('Module', bold: true, sizePt: 11)]),
        ],
        [
          DocParagraph(
            runs: [DocRun('Responsibility', bold: true, sizePt: 11)],
          ),
        ],
      ],
      [
        [
          DocParagraph(runs: [DocRun('Attacker', sizePt: 11)]),
        ],
        [
          DocParagraph(runs: [DocRun('Generates attack traffic', sizePt: 11)]),
        ],
      ],
      [
        [
          DocParagraph(runs: [DocRun('Defender', sizePt: 11)]),
        ],
        [
          DocParagraph(
            runs: [DocRun('Detects and blocks attacks', sizePt: 11)],
          ),
        ],
      ],
    ]),
    for (var i = 0; i < 4; i++)
      DocParagraph(
        align: DocAlign.justify,
        spaceAfterPt: 8,
        runs: [DocRun(body * 2, sizePt: 12)],
      ),
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('round-trip keeps section, alignment, spacing and figure size', () {
    final parsed = parseDocxRich(writeDocxRich(fixtureDoc()));
    expect(parsed.section.pageWidthPt, closeTo(595.3, 1));
    expect(parsed.section.pageHeightPt, closeTo(841.9, 1));
    expect(parsed.section.marginLeftPt, closeTo(72, 1));
    final title = parsed.blocks.first as DocParagraph;
    expect(title.align, DocAlign.center);
    expect(title.style, DocStyle.title);
    final image = parsed.blocks.whereType<DocImage>().single;
    expect(image.widthPt, closeTo(420, 1));
    expect(image.heightPt, closeTo(236, 1));
    final justified = parsed.blocks.whereType<DocParagraph>().where(
      (p) => p.align == DocAlign.justify,
    );
    expect(justified, isNotEmpty);
  });

  test('paginates into A4 pages without losing text', () {
    final parsed = parseDocxRich(writeDocxRich(fixtureDoc()));
    final pages = paginateDoc(parsed);
    expect(pages.length, greaterThanOrEqualTo(2));

    final contentH = parsed.section.contentHeightPt;
    for (final page in pages) {
      expect(page.usedPt, lessThanOrEqualTo(contentH + 0.5));
      expect(page.fragments, isNotEmpty);
    }

    // Title first, centered.
    final first = pages.first.fragments.first as ParaFragment;
    expect(first.para.text, contains('AI Cyber Attack'));
    expect(first.para.align, DocAlign.center);

    // Figure at authored width, caption right after it.
    final all = [for (final p in pages) ...p.fragments];
    final imageIndex = all.indexWhere((f) => f is ImageFragment);
    expect(imageIndex, greaterThan(0));
    final image = all[imageIndex] as ImageFragment;
    expect(image.widthPt, closeTo(420, 1));
    final caption = all[imageIndex + 1] as ParaFragment;
    expect(caption.para.text, contains('Figure 1:'));

    // No text lost across page splits.
    final renderedText = all
        .whereType<ParaFragment>()
        .map((f) => f.para.text)
        .join();
    expect(renderedText, contains('Complete Working Report'));
    expect(renderedText, contains('2.1 Key Features'));
    expect(renderedText, contains('Live dashboard'));
    final sourceChars = parsed.blocks
        .whereType<DocParagraph>()
        .map((p) => p.text.length)
        .fold(0, (a, b) => a + b);
    expect(renderedText.length, sourceChars);
  });

  testWidgets('page view renders sheets with page indicator', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final parsed = parseDocxRich(writeDocxRich(fixtureDoc()));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DocxPageView(doc: parsed)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(find.textContaining('Page 1 of'), findsOneWidget);
    final rendered = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((w) => w.text.toPlainText())
        .join(' | ');
    expect(rendered, contains('AI Cyber Attack'));
    expect(rendered, contains('Complete Working Report'));
  });

  testWidgets('golden: first page looks like a document page', (tester) async {
    tester.view.physicalSize = const Size(420, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final parsed = parseDocxRich(writeDocxRich(fixtureDoc()));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DocxPageView(doc: parsed)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(
      find.byType(DocxPageView),
      matchesGoldenFile('goldens/docx_page_view.png'),
    );
  });
}
