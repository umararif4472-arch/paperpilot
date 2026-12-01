import '../data/models/subject_model.dart';

class SubjectSuggestion {
  final SubjectModel subject;
  final double confidence; // 0..1
  final int score;
  const SubjectSuggestion({
    required this.subject,
    required this.confidence,
    required this.score,
  });
}

/// Pure-Dart, on-device subject detection.
///
/// Scoring is explainable, not a black box:
/// - subject name words found in the text: heavy weight
/// - seed keywords (typed by the user) + learned keywords: medium weight
/// - words that appear often in documents already filed under the
///   subject (the corpus): light weight
class SubjectClassifier {
  static const Set<String> _stopwords = {
    'the',
    'and',
    'for',
    'with',
    'this',
    'that',
    'from',
    'are',
    'was',
    'were',
    'has',
    'have',
    'had',
    'not',
    'but',
    'all',
    'can',
    'its',
    'it',
    'is',
    'in',
    'on',
    'of',
    'to',
    'a',
    'an',
    'by',
    'or',
    'as',
    'at',
    'be',
    'we',
    'you',
    'they',
    'them',
    'then',
    'than',
    'into',
    'over',
    'under',
    'between',
    'about',
    'which',
    'when',
    'what',
    'how',
    'why',
    'chapter',
    'page',
    'notes',
    'note',
    'lecture',
    'topic',
    'introduction',
    'example',
    'definition',
  };

  static List<String> tokenize(String text) {
    return RegExp(r'[a-z0-9]+')
        .allMatches(text.toLowerCase())
        .map((m) => m.group(0)!)
        .where((w) => w.length >= 3 && !_stopwords.contains(w))
        .toList();
  }

  /// Most frequent meaningful words in [text] — used for learning.
  static List<String> topWords(String text, {int count = 8}) {
    final freq = <String, int>{};
    for (final w in tokenize(text)) {
      freq[w] = (freq[w] ?? 0) + 1;
    }
    final sorted = freq.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(count).map((e) => e.key).toList();
  }

  /// [learnedKeywords] and [corpusBySubject] are keyed by subject id.
  /// Returns null when there is not enough signal to suggest anything.
  static SubjectSuggestion? suggest({
    required String text,
    required List<SubjectModel> subjects,
    Map<String, List<String>> learnedKeywords = const {},
    Map<String, String> corpusBySubject = const {},
  }) {
    if (subjects.isEmpty || text.trim().isEmpty) return null;
    final words = tokenize(text);
    if (words.isEmpty) return null;
    final wordSet = words.toSet();
    final freq = <String, int>{};
    for (final w in words) {
      freq[w] = (freq[w] ?? 0) + 1;
    }

    final scores = <SubjectModel, int>{};
    for (final subject in subjects) {
      var score = 0;
      // Subject name match — strongest signal.
      for (final nameWord in tokenize(subject.name)) {
        if (wordSet.contains(nameWord)) {
          score += 6 + ((freq[nameWord] ?? 1) - 1).clamp(0, 3);
        }
      }
      // Seed + learned keywords.
      final keywords = {
        ...subject.keywords.map((k) => k.toLowerCase()),
        ...(learnedKeywords[subject.id] ?? const <String>[]),
      };
      for (final keyword in keywords) {
        for (final kw in tokenize(keyword)) {
          if (wordSet.contains(kw)) score += 3;
        }
      }
      // Corpus: words common in notes already filed under this subject.
      final corpus = corpusBySubject[subject.id];
      if (corpus != null && corpus.isNotEmpty) {
        final corpusWords = tokenize(corpus).toSet();
        for (final w in wordSet) {
          if (corpusWords.contains(w)) score += 1;
        }
      }
      scores[subject] = score;
    }

    final ranked = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final best = ranked.first;
    if (best.value <= 0) return null;
    final second = ranked.length > 1 ? ranked[1].value : 0;
    final confidence = best.value / (best.value + second + 3);
    if (confidence < 0.34) return null;
    return SubjectSuggestion(
      subject: best.key,
      confidence: confidence.clamp(0, 0.98),
      score: best.value,
    );
  }
}
