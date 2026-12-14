import 'subject_classifier.dart';

/// Offline "Smart Notes" — extractive, NOT AI, and labelled so.
///
/// Pulls the most important sentences out of a document's text by
/// word-frequency scoring, plus definition-style lines. Runs
/// fully on-device; the real AI notes are the Premium feature.
class SmartNotes {
  static final _definitionPattern = RegExp(
    r'\b(is defined as|refers to|is called|is known as|means|is a |is an |is the )\b',
    caseSensitive: false,
  );

  /// Builds markdown-ish plain text notes from [text].
  /// Returns null when there is not enough text to be useful.
  static String? build(String title, String text, {int maxPoints = 12}) {
    final cleaned = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length < 200) return null;

    final sentences = cleaned
        .split(RegExp(r'(?<=[.!?])\s+'))
        .map((s) => s.trim())
        .where((s) => s.length >= 30 && s.length <= 320)
        .toList();
    if (sentences.length < 3) return null;

    final freq = <String, int>{};
    for (final w in SubjectClassifier.tokenize(cleaned)) {
      freq[w] = (freq[w] ?? 0) + 1;
    }

    double scoreOf(String sentence) {
      final words = SubjectClassifier.tokenize(sentence);
      if (words.isEmpty) return 0;
      var score = 0.0;
      for (final w in words.toSet()) {
        score += (freq[w] ?? 0).clamp(0, 6);
      }
      return score / (words.length + 4);
    }

    final ranked = [...sentences]
      ..sort((a, b) => scoreOf(b).compareTo(scoreOf(a)));
    final keyPoints = ranked.take(maxPoints).toList()
      // Present in document order, not score order.
      ..sort((a, b) => sentences.indexOf(a).compareTo(sentences.indexOf(b)));

    final definitions = sentences
        .where((s) => _definitionPattern.hasMatch(s))
        .take(8)
        .toList();

    final keyTerms = SubjectClassifier.topWords(cleaned, count: 10);

    final buffer = StringBuffer()
      ..writeln('Smart Notes — $title')
      ..writeln(
        '(Made offline on your phone from the document text. '
        'Not AI — key sentences picked automatically.)',
      )
      ..writeln()
      ..writeln('KEY POINTS');
    for (final point in keyPoints) {
      buffer.writeln('• $point');
    }
    if (definitions.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('DEFINITIONS');
      for (final d in definitions) {
        buffer.writeln('• $d');
      }
    }
    if (keyTerms.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('KEY TERMS')
        ..writeln(keyTerms.join(', '));
    }
    return buffer.toString().trim();
  }
}
