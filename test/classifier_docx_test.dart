import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/data/models/subject_model.dart';
import 'package:paperpilot/services/docx_service.dart';
import 'package:paperpilot/services/subject_classifier.dart';

void main() {
  final physics = SubjectModel(
    id: 'p',
    name: 'Physics',
    colorValue: 1,
    keywords: const ['motion', 'force'],
    createdAt: DateTime(2026),
  );
  final history = SubjectModel(
    id: 'h',
    name: 'History',
    colorValue: 2,
    keywords: const ['empire', 'war'],
    createdAt: DateTime(2026),
  );

  group('SubjectClassifier', () {
    test('detects Physics from keywords and name', () {
      final s = SubjectClassifier.suggest(
        text: 'Physics lecture: force and motion, velocity problems',
        subjects: [physics, history],
      );
      expect(s, isNotNull);
      expect(s!.subject.id, 'p');
      expect(s.confidence, greaterThan(0.4));
    });

    test('detects History from its keywords', () {
      final s = SubjectClassifier.suggest(
        text: 'The empire and the great war, kings and battles',
        subjects: [physics, history],
      );
      expect(s?.subject.id, 'h');
    });

    test('returns null with no signal', () {
      final s = SubjectClassifier.suggest(
        text: 'hello there friend',
        subjects: [physics, history],
      );
      expect(s, isNull);
    });

    test('learned keywords influence detection', () {
      final s = SubjectClassifier.suggest(
        text: 'thermodynamics entropy heat engine cycle',
        subjects: [physics, history],
        learnedKeywords: const {
          'p': ['thermodynamics', 'entropy'],
        },
      );
      expect(s?.subject.id, 'p');
    });

    test('topWords skips stopwords', () {
      final top = SubjectClassifier.topWords(
        'the force and the force with motion',
      );
      expect(top.first, 'force');
      expect(top, isNot(contains('the')));
    });
  });

  group('DocxService', () {
    test('creates a valid zip-based docx with escaped text', () {
      final bytes = DocxService.create(
        title: 'My <Title> & Notes',
        body: 'Line one\nLine two',
      );
      // ZIP magic bytes PK
      expect(bytes[0], 0x50);
      expect(bytes[1], 0x4B);
      expect(bytes.length, greaterThan(500));
    });
  });
}
