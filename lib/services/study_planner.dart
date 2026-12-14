import '../data/models/document_model.dart';
import '../data/models/study_plan_model.dart';

/// One revision task on one day.
class StudyTask {
  final String id;
  final DateTime date;
  final DocumentModel document;

  /// 'study' (first pass) or 'revise' (final quick pass).
  final String kind;
  final bool done;

  const StudyTask({
    required this.id,
    required this.date,
    required this.document,
    required this.kind,
    required this.done,
  });

  String get actionLabel => kind == 'revise' ? 'Revise' : 'Study';
}

/// Automatic revision-day planning (spaced repetition-lite).
///
/// - Days run from today until the day before the exam.
/// - Documents are weighted by type: quizzes, assignments and
///   past papers count double (practice beats re-reading), case
///   studies 1.5, slides/notes/other 1.
/// - Weighted documents are spread evenly across the study days
///   (heaviest first into the lightest day), so no day is loaded.
/// - The final two days (or final day, when time is short) are a
///   quick revision pass over everything, quizzes/past papers
///   first.
class StudyPlanner {
  static double weightFor(DocType type) => switch (type) {
    DocType.quiz => 2,
    DocType.assignment => 2,
    DocType.pastPaper => 2,
    DocType.caseStudy => 1.5,
    DocType.lectureSlides => 1,
    DocType.notes => 1,
    DocType.other => 1,
  };

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _id(DateTime date, DocumentModel doc, String kind) =>
      '${date.toIso8601String().substring(0, 10)}|${doc.path}|$kind';

  /// All tasks for [plan] over [documents], grouped by day.
  /// Empty when there are no documents or the exam has passed.
  static Map<DateTime, List<StudyTask>> buildSchedule({
    required StudyPlanModel plan,
    required List<DocumentModel> documents,
    DateTime? today,
  }) {
    final start = _day(today ?? DateTime.now());
    final exam = _day(plan.examDate);
    if (documents.isEmpty || !exam.isAfter(start)) return {};

    final totalDays = exam.difference(start).inDays; // study days
    final revisionDays = totalDays >= 4 ? 2 : (totalDays >= 2 ? 1 : 0);
    final studyDays = totalDays - revisionDays;

    final sorted = [...documents]
      ..sort((a, b) => weightFor(b.docType).compareTo(weightFor(a.docType)));

    final schedule = <DateTime, List<StudyTask>>{};
    void add(DateTime date, DocumentModel doc, String kind) {
      final id = _id(date, doc, kind);
      schedule
          .putIfAbsent(date, () => [])
          .add(
            StudyTask(
              id: id,
              date: date,
              document: doc,
              kind: kind,
              done: plan.doneTaskIds.contains(id),
            ),
          );
    }

    if (studyDays > 0) {
      // Greedy balanced spread: heaviest document into the
      // currently lightest day.
      final loads = List<double>.filled(studyDays, 0);
      final buckets = List.generate(studyDays, (_) => <DocumentModel>[]);
      for (final doc in sorted) {
        var lightest = 0;
        for (var i = 1; i < studyDays; i++) {
          if (loads[i] < loads[lightest]) lightest = i;
        }
        buckets[lightest].add(doc);
        loads[lightest] += weightFor(doc.docType);
      }
      for (var i = 0; i < studyDays; i++) {
        final date = start.add(Duration(days: i));
        for (final doc in buckets[i]) {
          add(date, doc, 'study');
        }
      }
    }

    // Final revision pass(es): everything, practice material first.
    for (var r = 0; r < revisionDays; r++) {
      final date = start.add(Duration(days: studyDays + r));
      for (final doc in sorted) {
        add(date, doc, 'revise');
      }
    }

    return schedule;
  }
}
