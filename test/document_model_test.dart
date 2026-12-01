import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/data/models/document_model.dart';
import 'package:paperpilot/data/models/subject_model.dart';

void main() {
  group('DocumentModel', () {
    test('round-trips through JSON including subjectId', () {
      final doc = DocumentModel(
        name: 'a.pdf',
        path: '/tmp/a.pdf',
        size: 2048,
        createdAt: DateTime(2026, 12, 1),
        subjectId: 's1',
      );
      final restored = DocumentModel.fromJson(doc.toJson());
      expect(restored.name, 'a.pdf');
      expect(restored.subjectId, 's1');
      expect(restored.formattedSize, '2.0 KB');
    });

    test('old JSON without subjectId loads as Unsorted', () {
      final restored = DocumentModel.fromJson({
        'name': 'old.pdf',
        'path': '/tmp/old.pdf',
        'size': 500,
        'createdAt': '2026-01-01T00:00:00.000',
      });
      expect(restored.subjectId, isNull);
      expect(restored.formattedSize, '500 B');
    });
  });

  group('SubjectModel', () {
    test('round-trips through JSON with keywords', () {
      final subject = SubjectModel(
        id: 's1',
        name: 'Physics',
        colorValue: 0xFF5146E5,
        keywords: const ['motion', 'force'],
        createdAt: DateTime(2026, 12, 1),
      );
      final restored = SubjectModel.fromJson(subject.toJson());
      expect(restored.name, 'Physics');
      expect(restored.keywords, ['motion', 'force']);
    });
  });
}
