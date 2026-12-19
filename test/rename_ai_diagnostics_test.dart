import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:paperpilot/core/human_error.dart';
import 'package:paperpilot/providers/app_provider.dart';
import 'package:paperpilot/services/ai_study_service.dart';
import 'package:paperpilot/services/document_rename.dart';
import 'package:paperpilot/services/pdf_text.dart';

import 'test_harness.dart';

/// v1.13.2: rename feature + AI Study diagnosis fixes.
void main() {
  group('DocumentRename rules', () {
    test('preserves extension, accepts typed extension', () {
      expect(
        DocumentRename.validatedFileName('Lecture 5.pdf', 'DB Notes'),
        'DB Notes.pdf',
      );
      expect(
        DocumentRename.validatedFileName('Lecture 5.pdf', 'DB Notes.pdf'),
        'DB Notes.pdf',
      );
      expect(
        DocumentRename.validatedFileName('scan.JPG', 'Receipt'),
        'Receipt.JPG',
      );
      // Dots inside the stem are fine.
      expect(
        DocumentRename.validatedFileName('a.pdf', 'v1.2 notes'),
        'v1.2 notes.pdf',
      );
    });

    test('rejects empty, separators and hostile characters', () {
      for (final bad in [
        '',
        '   ',
        'a/b',
        r'a\b',
        'a:b',
        'a*b',
        'a?b',
        'a"b',
        'a<b',
        'a|b',
        '..',
        'name.',
      ]) {
        expect(
          () => DocumentRename.validatedFileName('x.pdf', bad),
          throwsA(isA<Exception>()),
          reason: 'should reject "$bad"',
        );
      }
    });

    test('stem/extension split', () {
      expect(DocumentRename.stemOf('Lecture 5.pdf'), 'Lecture 5');
      expect(DocumentRename.extensionOf('Lecture 5.pdf'), '.pdf');
      expect(DocumentRename.stemOf('noext'), 'noext');
      expect(DocumentRename.extensionOf('noext'), '');
    });
  });

  group('AppProvider.renameDocument', () {
    setUp(TestHarness.setUp);
    tearDown(TestHarness.tearDown);

    test('renames file on disk, model and persisted storage', () async {
      final app = AppProvider();
      await app.loadAll();
      final file = File('${TestHarness.root.path}/old_name.pdf');
      await file.writeAsString('%PDF-fake');
      final doc = await app.registerExistingFile(file.path);

      final renamed = await app.renameDocument(doc, 'Database Lecture 5');
      expect(renamed.name, 'Database Lecture 5.pdf');
      expect(await File(renamed.path).exists(), isTrue);
      expect(await file.exists(), isFalse);
      expect(app.documents.single.name, 'Database Lecture 5.pdf');

      // Persisted: a fresh provider loads the new name/path.
      final reloaded = AppProvider();
      await reloaded.loadAll();
      expect(reloaded.documents.single.name, 'Database Lecture 5.pdf');
      expect(reloaded.documents.single.path, renamed.path);
    });

    test('collision and invalid names leave document untouched', () async {
      final app = AppProvider();
      await app.loadAll();
      final a = File('${TestHarness.root.path}/a.pdf')..writeAsStringSync('a');
      final b = File('${TestHarness.root.path}/b.pdf')..writeAsStringSync('b');
      final docA = await app.registerExistingFile(a.path);
      await app.registerExistingFile(b.path);

      await expectLater(
        app.renameDocument(docA, 'b'),
        throwsA(predicate((e) => e.toString().contains('already exists'))),
      );
      await expectLater(
        app.renameDocument(docA, 'x/y'),
        throwsA(isA<Exception>()),
      );
      expect(await a.exists(), isTrue);
      expect(app.documents.firstWhere((d) => d.path == a.path).name, 'a.pdf');
    });
  });

  group('PDF embedded text (AI Study root cause)', () {
    test('extracts real text from a generated PDF', () async {
      final pdf = pw.Document();
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) => pw.Text(
            'Database Systems Lecture Five. Normalization removes '
            'redundancy and prevents update anomalies in tables. '
            'First normal form requires atomic values in every cell.',
          ),
        ),
      );
      final bytes = Uint8List.fromList(await pdf.save());
      final text = extractPdfText(bytes);
      expect(text, contains('Normalization'));
      expect(text, contains('atomic values'));
      expect(pdfTextLooksReadable(text), isTrue);
    });

    test('image-only / non-PDF bytes yield no readable text', () {
      expect(extractPdfText(Uint8List.fromList('not a pdf'.codeUnits)), '');
      expect(pdfTextLooksReadable(''), isFalse);
      expect(
        pdfTextLooksReadable(r'#$% ^&* ()_+ ={} []|\ ;:<>,.?/~` #$% ^&*'),
        isFalse,
      );
    });
  });

  group('AI failure classification (no more generic "busy")', () {
    test('each real cause maps to its own human message', () {
      final cases = <Object, AiFailureKind>{
        Exception(
          'SocketException: Failed host lookup: '
          "'firebasevertexai.googleapis.com'",
        ): AiFailureKind.noInternet,
        QuotaExceeded('Quota exceeded for quota metric'): AiFailureKind.quota,
        Exception('RESOURCE_EXHAUSTED: quota'): AiFailureKind.quota,
        Exception('PERMISSION_DENIED: App Check token is invalid'):
            AiFailureKind.blockedByVerification,
        InvalidApiKey('API key not valid'): AiFailureKind.notSetUp,
        ServiceApiNotEnabled('paperpilot-22c1e'): AiFailureKind.notSetUp,
        Exception('[core/no-app] No Firebase App'): AiFailureKind.notSetUp,
        UnsupportedUserLocation(): AiFailureKind.locationUnsupported,
        Exception('UNAUTHENTICATED: 401'): AiFailureKind.signInNeeded,
        TimeoutException('slow'): AiFailureKind.timeout,
        ServerException('Server Error [503]: overloaded'):
            AiFailureKind.serverBusy,
        Exception('models/gemini-x is not found for API version'):
            AiFailureKind.modelUnavailable,
        // Exact live server message 2026-12-19 (retired model),
        // wrapped by the SDK in ServerException — must NOT
        // collapse into "AI is busy" again.
        ServerException(
          'This model models/gemini-2.5-flash is no longer '
          'available to new users. Please update your code to '
          'use models/gemini-3.5-flash-lite',
        ): AiFailureKind.modelUnavailable,
        ServerException('Permission denied on the service.'):
            AiFailureKind.notSetUp,
      };
      for (final entry in cases.entries) {
        final failure = AiStudyService.classifyError(entry.key);
        expect(failure.kind, entry.value, reason: '${entry.key}');
        // Message must survive humanError untouched (shown as-is).
        expect(humanError(failure), failure.message);
        expect(failure.message.length, lessThanOrEqualTo(160));
      }
    });

    test('non-retryable causes do not burn the Lite retry', () {
      expect(
        AiStudyService.classifyError(QuotaExceeded('quota')).isRetryable,
        isFalse,
      );
      expect(
        AiStudyService.classifyError(Exception('PERMISSION_DENIED'))
            .isRetryable,
        isFalse,
      );
      expect(
        AiStudyService.classifyError(ServerException('503 overloaded'))
            .isRetryable,
        isTrue,
      );
    });

    test(
      'empty document text fails specifically, before any AI call',
      () async {
        await expectLater(
          AiStudyService.generateNotes('Empty', '   '),
          throwsA(
            predicate(
              (e) =>
                  e is AiStudyException &&
                  e.kind == AiFailureKind.emptyDocumentText,
            ),
          ),
        );
      },
    );
  });
}
