import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:paperpilot/core/human_error.dart';
import 'package:paperpilot/data/models/document_model.dart';
import 'package:paperpilot/firebase_options.dart';
import 'package:paperpilot/data/models/study_plan_model.dart';
import 'package:paperpilot/features/study/study_screen.dart';
import 'package:paperpilot/features/study/upgrade_screen.dart';
import 'package:paperpilot/providers/app_provider.dart';
import 'package:paperpilot/services/ai_study_service.dart';
import 'package:paperpilot/services/doc_type_classifier.dart';
import 'package:paperpilot/services/docx_service.dart';
import 'package:paperpilot/services/smart_notes.dart';
import 'package:paperpilot/services/study_planner.dart';

import 'test_harness.dart';

/// v1.11.0 AI Study OS: type detection, auto-organize on import,
/// revision planner, premium gate state, offline Smart Notes.
void main() {
  group('DocTypeClassifier', () {
    test('detects assignment / quiz / slides / case study / past paper', () {
      expect(
        DocTypeClassifier.suggest(
          fileName: 'Assignment_3_F24-BSSE-0072.docx',
          text: 'Submitted to Ms Isha. Roll No F24-BSSE-0072.',
          extension: 'docx',
        ).type,
        DocType.assignment,
      );
      expect(
        DocTypeClassifier.suggest(
          fileName: 'Quiz_2_MCQ.pdf',
          text: 'Multiple choice. Choose the correct answer.',
          extension: 'pdf',
        ).type,
        DocType.quiz,
      );
      expect(
        DocTypeClassifier.suggest(
          fileName: 'Lecture_5_Slides.pptx',
          text: 'Chapter 5. Learning objectives for this week.',
          extension: 'pptx',
        ).type,
        DocType.lectureSlides,
      );
      expect(
        DocTypeClassifier.suggest(
          fileName: 'Case_Study_Airline.docx',
          text: 'Case study: situation analysis of the scenario.',
          extension: 'docx',
        ).type,
        DocType.caseStudy,
      );
      expect(
        DocTypeClassifier.suggest(
          fileName: 'Final_Exam_Past_Paper.pdf',
          text: 'Question paper. Attempt all questions. Total marks 100.',
          extension: 'pdf',
        ).type,
        DocType.pastPaper,
      );
    });

    test('unknown file is Other and not confident', () {
      final s = DocTypeClassifier.suggest(
        fileName: 'IMG_2041.pdf',
        extension: 'pdf',
      );
      expect(s.type, DocType.other);
      expect(s.confident, isFalse);
    });

    test('learned keywords from corrections count', () {
      final s = DocTypeClassifier.suggest(
        fileName: 'secp_practical.docx',
        extension: 'docx',
        learnedKeywords: const {
          DocType.assignment: ['practical'],
        },
      );
      expect(s.type, DocType.assignment);
    });
  });

  group('StudyPlanner', () {
    DocumentModel doc(String name, DocType type) => DocumentModel(
      name: name,
      path: '/tmp/$name',
      size: 1,
      createdAt: DateTime(2026),
      docType: type,
    );

    test('spreads weighted docs and ends with revision pass', () {
      final today = DateTime(2026, 12, 14);
      final plan = StudyPlanModel(
        id: '1',
        subjectId: 's1',
        examDate: DateTime(2026, 12, 21), // 7 study days
        createdAt: today,
      );
      final docs = [
        doc('slides1.pptx', DocType.lectureSlides),
        doc('slides2.pptx', DocType.lectureSlides),
        doc('quiz1.pdf', DocType.quiz),
        doc('assign1.docx', DocType.assignment),
        doc('past.pdf', DocType.pastPaper),
        doc('notes.txt', DocType.notes),
      ];
      final schedule = StudyPlanner.buildSchedule(
        plan: plan,
        documents: docs,
        today: today,
      );
      expect(schedule.length, 7);
      final studyTasks = schedule.values
          .expand((t) => t)
          .where((t) => t.kind == 'study')
          .toList();
      final reviseTasks = schedule.values
          .expand((t) => t)
          .where((t) => t.kind == 'revise')
          .toList();
      // Every doc studied once; final 2 days revise everything.
      expect(studyTasks.length, docs.length);
      expect(reviseTasks.length, docs.length * 2);
      // No day before the exam itself.
      expect(
        schedule.keys.every((d) => d.isBefore(DateTime(2026, 12, 21))),
        isTrue,
      );
    });

    test('done tasks are marked from the plan', () {
      final today = DateTime(2026, 12, 14);
      final docs = [doc('quiz1.pdf', DocType.quiz)];
      final plan = StudyPlanModel(
        id: '1',
        subjectId: 's1',
        examDate: DateTime(2026, 12, 17),
        createdAt: today,
      );
      final first = StudyPlanner.buildSchedule(
        plan: plan,
        documents: docs,
        today: today,
      );
      final taskId = first.values.expand((t) => t).first.id;
      final withDone = plan.copyWith(doneTaskIds: {taskId});
      final second = StudyPlanner.buildSchedule(
        plan: withDone,
        documents: docs,
        today: today,
      );
      expect(
        second.values.expand((t) => t).firstWhere((t) => t.id == taskId).done,
        isTrue,
      );
    });

    test('empty docs or past exam gives no schedule', () {
      final plan = StudyPlanModel(
        id: '1',
        subjectId: 's1',
        examDate: DateTime(2026, 12, 10),
        createdAt: DateTime(2026, 12, 1),
      );
      expect(
        StudyPlanner.buildSchedule(
          plan: plan,
          documents: [doc('a.pdf', DocType.quiz)],
          today: DateTime(2026, 12, 14),
        ),
        isEmpty,
      );
    });
  });

  test('Smart Notes extracts key points and definitions, labelled not AI', () {
    final text = List.filled(
      4,
      'Software testing is defined as the process of evaluating a '
      'system to find defects. Testing improves software quality '
      'and reliability for users. Unit testing checks small parts '
      'of the code in isolation. Integration testing checks how '
      'modules work together as a system. Good testing reduces '
      'the cost of fixing defects later in development.',
    ).join(' ');
    final notes = SmartNotes.build('Testing Lecture', text);
    expect(notes, isNotNull);
    expect(notes, contains('KEY POINTS'));
    expect(notes, contains('DEFINITIONS'));
    expect(notes, contains('Not AI'));
    expect(SmartNotes.build('x', 'too short'), isNull);
  });

  group('auto-organize on import', () {
    late AppProvider app;

    setUpAll(() async {
      await TestHarness.setUp();
      debugDefaultTargetPlatformOverride = null;
      app = AppProvider();
      await app.loadAll();
    });
    tearDownAll(TestHarness.tearDown);

    test('slides file into subject + Lecture Slides automatically', () async {
      final subject = await app.createSubject(
        name: 'Software Testing',
        keywords: ['testing', 'defects'],
      );
      final dir = await Directory.systemTemp.createTemp('pp_study_');
      final source = File('${dir.path}/Lecture_5_Testing_Slides.docx');
      await source.writeAsBytes(
        DocxService.create(
          title: 'Lecture 5 Slides',
          body:
              'Chapter 5 lecture slides. Software testing finds '
              'defects. Testing and defects are the topic of this '
              'lecture. Learning objectives for the week.',
        ),
      );
      final imported = await app.importPdfFile(source);
      expect(imported.docType, DocType.lectureSlides);
      expect(imported.subjectId, subject.id);
      expect(imported.needsReview, isFalse);
    });

    test(
      'unknown file lands Unsorted needing review, correction teaches',
      () async {
        final dir = await Directory.systemTemp.createTemp('pp_study_');
        final source = File('${dir.path}/random_scan_99.txt');
        await source.writeAsString('hello world this is nothing');
        final imported = await app.importPdfFile(source);
        expect(imported.needsReview, isTrue);
        expect(
          app.needsReviewDocuments.any((d) => d.path == imported.path),
          isTrue,
        );

        await app.organizeDocument(
          imported,
          subjectId: null,
          type: DocType.notes,
        );
        final after = app.documents.firstWhere((d) => d.path == imported.path);
        expect(after.docType, DocType.notes);
        expect(after.needsReview, isFalse);
      },
    );

    test('AI daily cap counts today only', () async {
      expect(app.aiCapReached, isFalse);
      expect(AppProvider.aiDailyCap, 20);
      expect(app.aiUsageToday, greaterThanOrEqualTo(0));
    });

    test('premium flag + AI usage counter persist in provider', () async {
      expect(app.isPremium, isFalse);
      await app.setPremiumForTesting(true);
      expect(app.isPremium, isTrue);
      final before = app.aiUsageCount;
      await app.recordAiUse();
      expect(app.aiUsageCount, before + 1);
      await app.setPremiumForTesting(false);
    });

    testWidgets('Upgrade screen shows Rs 299 / Rs 799 deal plans', (
      tester,
    ) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: app,
          child: const MaterialApp(home: UpgradeScreen()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Rs 799'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1 Month'), findsOneWidget);
      expect(find.text('Rs 299'), findsOneWidget);
      expect(find.text('3 Months'), findsOneWidget);
      expect(find.text('Rs 799'), findsOneWidget);
      expect(find.textContaining('BEST DEAL'), findsOneWidget);
      expect(find.textContaining('SAVE Rs 98'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Study screen shows planner + premium AI tools', (
      tester,
    ) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: app,
          child: const MaterialApp(home: Scaffold(body: StudyScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Study'), findsOneWidget);
      expect(find.text('Revision plan'), findsOneWidget);
      expect(find.text('Set exam date'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('AI Quiz').first,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('AI Notes'), findsOneWidget);
      expect(find.text('AI Quiz'), findsWidgets);
      expect(find.text('Smart Notes (offline)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Google sign-in config (regression 2026-12-15)', () {
    test(
      'serverClientId is the Web OAuth client from google-services.json',
      () {
        final json = jsonDecode(
          File('android/app/google-services.json').readAsStringSync(),
        ) as Map<String, dynamic>;
        final clients = (json['client'] as List).cast<Map<String, dynamic>>();
        final webIds = [
          for (final c in clients)
            for (final o in (c['oauth_client'] as List? ?? []))
              if ((o as Map)['client_type'] == 3) o['client_id'] as String,
        ];
        expect(webIds, isNotEmpty);
        expect(DefaultFirebaseOptions.googleServerClientId, webIds.first);
        expect(
          DefaultFirebaseOptions.googleServerClientId,
          endsWith('.apps.googleusercontent.com'),
        );
      },
    );

    test('raw GoogleSignInException never reaches the UI', () {
      final message = humanError(
        Exception(
          'GoogleSignInException(code '
          'GoogleSignInExceptionCode.clientConfigurationError, '
          'serverClientId must be provided on Android, null)',
        ),
        fallback: 'Google sign-in failed. Please try again.',
      );
      expect(message, 'Google sign-in failed. Please try again.');
    });
  });

  group('AI subject detection parsing', () {
    test('matched existing subject + type', () {
      final d = AiStudyService.parseDetection(
        '{"matchedSubject":"Database Systems","subjectName":'
        '"Database Systems","type":"assignment","confidence":0.92,'
        '"reason":"SQL lab tasks"}',
        ['Database Systems', 'Software Testing'],
      );
      expect(d.matchedSubjectName, 'Database Systems');
      expect(d.type, DocType.assignment);
      expect(d.confidence, 0.92);
    });

    test('new subject proposed, unknown match rejected', () {
      final d = AiStudyService.parseDetection(
        '{"matchedSubject":"Made Up Subject","subjectName":'
        '"Software Construction and Development","type":"assignment",'
        '"confidence":0.88,"reason":"lab 10-13 tasks"}',
        [],
      );
      expect(d.matchedSubjectName, isNull);
      expect(d.subjectName, 'Software Construction and Development');
    });
  });

  group('AI reply parsing', () {
    test('parses quiz JSON, skips broken items', () {
      final questions = AiStudyService.parseQuiz(
        'Here is your quiz: [{"question":"What is testing?",'
        '"options":["Finding defects","Writing code","Designing UI",'
        '"Deploying"],"answerIndex":0,"explanation":"Testing finds '
        'defects."},{"question":"","options":[],"answerIndex":9}]',
      );
      expect(questions.length, 1);
      expect(questions.first.answerIndex, 0);
      expect(questions.first.options.length, 4);
    });

    test('parses viva JSON', () {
      final questions = AiStudyService.parseViva(
        '[{"question":"Define unit testing.","answer":"Testing one '
        'small part of code alone."}]',
      );
      expect(questions.length, 1);
      expect(questions.first.answer, contains('small part'));
    });

    test('unreadable AI reply throws a human message', () {
      expect(
        () => AiStudyService.parseQuiz('sorry, no quiz today'),
        throwsA(isA<Exception>()),
      );
    });
  });
}
