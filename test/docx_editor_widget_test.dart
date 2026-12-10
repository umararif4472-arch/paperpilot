import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';
import 'package:paperpilot/data/models/document_model.dart';
import 'package:paperpilot/features/editor/docx_editor_screen.dart';
import 'package:paperpilot/features/viewer/file_viewer_screens.dart';
import 'package:paperpilot/providers/app_provider.dart';
import 'package:paperpilot/services/docx_rich.dart';

import 'test_harness.dart';

/// v1.8.1 hotfix regression: opening Edit on a Word file with
/// pictures AND a table (Umar's assignment report) must render
/// the document in the rich editor — never a grey ErrorWidget.
void main() {
  setUpAll(() async {
    await TestHarness.setUp();
    // Widget tests verify foundation debug vars are unset.
    debugDefaultTargetPlatformOverride = null;
  });
  tearDownAll(TestHarness.tearDown);

  testWidgets('editor opens image+table docx and renders content', (
    tester,
  ) async {
    final rich = RichDoc([
      DocParagraph(
        style: DocStyle.title,
        runs: [DocRun('Assignment 3 Report')],
      ),
      DocParagraph(runs: [DocRun('Screenshot of the game:')]),
      DocImage(
        Uint8List.fromList(img.encodePng(img.Image(width: 40, height: 30))),
        'png',
      ),
      DocTable([
        [
          [
            DocParagraph(runs: [DocRun('Feature', bold: true)]),
          ],
          [
            DocParagraph(runs: [DocRun('Status', bold: true)]),
          ],
        ],
        [
          [
            DocParagraph(runs: [DocRun('Movement')]),
          ],
          [
            DocParagraph(runs: [DocRun('Done')]),
          ],
        ],
      ]),
      DocParagraph(runs: [DocRun('Conclusion paragraph.')]),
    ]);
    final file = File('${TestHarness.root.path}/Assignment_3.docx');
    // Real file IO must run outside the fake-async zone.
    await tester.runAsync(() => file.writeAsBytes(writeDocxRich(rich)));

    final doc = DocumentModel(
      name: 'Assignment_3.docx',
      path: file.path,
      size: await tester.runAsync(file.length) ?? 0,
      createdAt: DateTime(2026),
      kind: 'docx',
    );

    await tester.runAsync(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: AppProvider(),
          // Same delegates as lib/app.dart — this guards the real
          // configuration that grey-screened in v1.8.0.
          child: MaterialApp(
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              FlutterQuillLocalizations.delegate,
            ],
            supportedLocales: const [Locale('en')],
            home: DocxEditorScreen(document: doc),
          ),
        ),
      );
      // Let the async file load + parse complete (real IO).
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final exception = tester.takeException();
    expect(exception, isNull, reason: 'editor crashed: $exception');
    expect(find.byType(ErrorWidget), findsNothing);
    // Quill renders into RichText spans, not Text widgets.
    final richTexts = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((w) => w.text.toPlainText())
        .join(' | ');
    expect(richTexts, contains('Assignment 3 Report'));
  });

  testWidgets('formatted viewer renders the same image+table docx', (
    tester,
  ) async {
    final rich = RichDoc([
      DocParagraph(
        style: DocStyle.title,
        runs: [DocRun('Assignment 3 Report')],
      ),
      DocImage(
        Uint8List.fromList(img.encodePng(img.Image(width: 40, height: 30))),
        'png',
      ),
      DocTable([
        [
          [
            DocParagraph(runs: [DocRun('Feature')]),
          ],
          [
            DocParagraph(runs: [DocRun('Done')]),
          ],
        ],
      ]),
    ]);
    final file = File('${TestHarness.root.path}/Assignment_view.docx');
    await tester.runAsync(() => file.writeAsBytes(writeDocxRich(rich)));
    final doc = DocumentModel(
      name: 'Assignment_view.docx',
      path: file.path,
      size: await tester.runAsync(file.length) ?? 0,
      createdAt: DateTime(2026),
      kind: 'docx',
    );

    await tester.runAsync(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: AppProvider(),
          child: MaterialApp(home: DocxViewScreen(document: doc)),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    final rendered = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((w) => w.text.toPlainText())
        .join(' | ');
    expect(rendered, contains('Assignment 3 Report'));
    expect(rendered, contains('Feature'));
  });
}
