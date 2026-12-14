import '../data/models/document_model.dart';

class DocTypeSuggestion {
  final DocType type;
  final double confidence; // 0..1
  final int score;
  const DocTypeSuggestion({
    required this.type,
    required this.confidence,
    required this.score,
  });

  /// Confident enough to file without asking.
  bool get confident => confidence >= 0.55 && score >= 4;
}

/// Pure-Dart, on-device document-type detection (AI Study OS).
///
/// Explainable keyword scoring, like the subject classifier:
/// filename signals weigh most, then text signals, then words the
/// user taught it by correcting earlier documents. Extension is a
/// weak prior (.pptx leans lecture slides). Low confidence files
/// as Other and asks the user once — never silently misfiled.
class DocTypeClassifier {
  /// Phrase/word signals per type. Multi-word phrases match on the
  /// normalized text; single words match whole tokens.
  static const Map<DocType, List<String>> _signals = {
    DocType.assignment: [
      'assignment',
      'homework',
      'submitted to',
      'submitted by',
      'roll no',
      'roll number',
      'submission date',
      'due date',
      'task',
      'lab report',
      'practical file',
    ],
    DocType.quiz: [
      'quiz',
      'mcq',
      'mcqs',
      'multiple choice',
      'choose the correct',
      'viva',
      'short questions',
      'test',
    ],
    DocType.lectureSlides: [
      'lecture',
      'slides',
      'slide',
      'chapter',
      'week',
      'presentation',
      'learning objectives',
      'outline',
    ],
    DocType.caseStudy: [
      'case study',
      'case analysis',
      'case',
      'scenario',
      'situation analysis',
    ],
    DocType.pastPaper: [
      'past paper',
      'question paper',
      'final exam',
      'final term',
      'midterm',
      'mid term',
      'terminal exam',
      'previous year',
      'attempt all questions',
      'total marks',
      'paper pattern',
    ],
    DocType.notes: [
      'notes',
      'note',
      'summary',
      'handwritten',
      'revision',
      'key points',
      'definitions',
    ],
  };

  static String _normalize(String text) =>
      ' ${text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ')} ';

  static DocTypeSuggestion suggest({
    required String fileName,
    String text = '',
    String extension = '',
    Map<DocType, List<String>> learnedKeywords = const {},
  }) {
    final nameNorm = _normalize(fileName);
    final textNorm = _normalize(text);
    final scores = <DocType, int>{for (final t in DocType.values) t: 0};

    for (final entry in _signals.entries) {
      var score = 0;
      for (final signal in entry.value) {
        final needle = ' $signal ';
        if (nameNorm.contains(needle)) score += 6;
        // Text: count up to 3 occurrences, 2 points each.
        var from = 0;
        var hits = 0;
        while (hits < 3) {
          final at = textNorm.indexOf(needle, from);
          if (at < 0) break;
          hits++;
          from = at + needle.length;
        }
        score += hits * 2;
      }
      // Words learned from the user's own corrections.
      for (final word in learnedKeywords[entry.key] ?? const <String>[]) {
        final needle = ' ${word.toLowerCase()} ';
        if (nameNorm.contains(needle)) score += 5;
        if (textNorm.contains(needle)) score += 2;
      }
      scores[entry.key] = score;
    }

    // Weak extension priors.
    switch (extension.toLowerCase()) {
      case 'pptx':
        scores[DocType.lectureSlides] = scores[DocType.lectureSlides]! + 4;
      case 'xlsx':
        scores[DocType.caseStudy] = scores[DocType.caseStudy]! + 1;
    }

    final ranked = scores.entries.where((e) => e.key != DocType.other).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final best = ranked.first;
    if (best.value <= 0) {
      return const DocTypeSuggestion(
        type: DocType.other,
        confidence: 0,
        score: 0,
      );
    }
    final second = ranked.length > 1 ? ranked[1].value : 0;
    final confidence = best.value / (best.value + second + 3);
    return DocTypeSuggestion(
      type: best.key,
      confidence: confidence.clamp(0, 0.98),
      score: best.value,
    );
  }
}
