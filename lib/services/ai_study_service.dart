import 'dart:async';
import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:flutter/foundation.dart';

import '../data/models/document_model.dart';
import 'google_auth_service.dart';

/// Why an AI call failed, in terms a student can act on.
/// v1.13.2: every failure used to collapse into "AI is busy",
/// which hid the real cause (no internet, quota, App Check
/// blocking, empty document text...) and made the feature look
/// simply broken on Umar's phone.
enum AiFailureKind {
  noInternet,
  signInNeeded,
  quota,
  blockedByVerification,
  notSetUp,
  locationUnsupported,
  emptyDocumentText,
  timeout,
  modelUnavailable,
  serverBusy,
  unknown,
}

/// AI failure with a short human [message] safe to show as-is
/// (passes humanError untouched) plus the classified [kind].
class AiStudyException implements Exception {
  final AiFailureKind kind;
  final String message;
  const AiStudyException(this.kind, this.message);

  /// Only transient failures are worth the Flash-Lite retry;
  /// retrying quota/permission/setup errors just delays the
  /// same answer and burns quota.
  bool get isRetryable =>
      kind == AiFailureKind.serverBusy ||
      kind == AiFailureKind.timeout ||
      kind == AiFailureKind.modelUnavailable ||
      kind == AiFailureKind.unknown;

  @override
  String toString() => message;
}

/// One AI-generated MCQ.
class AiQuizQuestion {
  final String question;
  final List<String> options;
  final int answerIndex;
  final String explanation;
  const AiQuizQuestion({
    required this.question,
    required this.options,
    required this.answerIndex,
    required this.explanation,
  });
}

/// One AI-generated viva question with a model answer.
class AiVivaQuestion {
  final String question;
  final String answer;
  const AiVivaQuestion({required this.question, required this.answer});
}

/// Result of AI subject+type detection from document content.
class AiDetection {
  /// Exact name of a matching user subject, or null.
  final String? matchedSubjectName;

  /// Detected subject name (may be new to the user).
  final String subjectName;
  final DocType type;
  final double confidence;
  final String reason;
  const AiDetection({
    required this.matchedSubjectName,
    required this.subjectName,
    required this.type,
    required this.confidence,
    required this.reason,
  });
}

/// AI study generation via Firebase AI Logic (free Gemini
/// Developer API on the PaperPilot Spark project, enabled
/// 2026-12-14). No App Check provider is added on purpose:
/// enforcement is monitoring-only, and a debug provider would
/// self-block release builds (NeighborMart lesson).
///
/// Models verified live against paperpilot-22c1e on
/// 2026-12-19: gemini-2.5-flash/-lite now return 404
/// "no longer available to new users" (the real cause behind
/// Umar's "AI is busy" screenshot), while both models below
/// returned 200. Lite first (fast, free-tier friendly), the
/// rolling latest alias as fallback so a future retirement
/// of the pinned model does not kill AI Study again.
class AiStudyService {
  static const _models = ['gemini-3.5-flash-lite', 'gemini-flash-lite-latest'];
  static const _maxChars = 24000;

  static String _clip(String text) {
    final trimmed = text.trim();
    return trimmed.length <= _maxChars
        ? trimmed
        : trimmed.substring(0, _maxChars);
  }

  /// Classifies any error from the Firebase AI SDK / network
  /// into a specific, human, actionable failure. Pure and
  /// testable: diagnostics tests feed it the real SDK exception
  /// shapes so a phone failure can be identified from its words.
  @visibleForTesting
  static AiStudyException classifyError(Object error) {
    if (error is AiStudyException) return error;
    final raw = error.toString();
    final lower = raw.toLowerCase();
    AiStudyException make(AiFailureKind kind, String message) =>
        AiStudyException(kind, message);
    if (error is TimeoutException || lower.contains('timed out')) {
      return make(
        AiFailureKind.timeout,
        'AI took too long to reply. Check your internet and '
        'try again.',
      );
    }
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('connection refused') ||
        lower.contains('connection reset') ||
        lower.contains('clientexception') ||
        lower.contains('no address associated')) {
      return make(
        AiFailureKind.noInternet,
        'No internet connection. Connect to Wi-Fi or mobile '
        'data, then try AI again.',
      );
    }
    if (error is QuotaExceeded ||
        lower.contains('resource_exhausted') ||
        lower.contains('quota') ||
        lower.contains('429')) {
      return make(
        AiFailureKind.quota,
        'AI limit reached (too many requests). Wait a few '
        'minutes and try again.',
      );
    }
    if (lower.contains('permission denied on the service') ||
        lower.contains('requests to this api')) {
      return make(
        AiFailureKind.notSetUp,
        'AI is not set up correctly in this build (Firebase '
        'AI Logic). Please report this exact message.',
      );
    }
    if (lower.contains('app check') ||
        lower.contains('appcheck') ||
        lower.contains('permission_denied') ||
        lower.contains('permission denied') ||
        lower.contains('403')) {
      return make(
        AiFailureKind.blockedByVerification,
        'AI is blocked by app verification (App Check). '
        'Please report this exact message.',
      );
    }
    if (error is InvalidApiKey ||
        error is ServiceApiNotEnabled ||
        lower.contains('api key') ||
        lower.contains('api_key_invalid') ||
        lower.contains('enable firebase ai logic') ||
        lower.contains('permission denied on the service') ||
        lower.contains('requests to this api') ||
        lower.contains('core/no-app') ||
        lower.contains('no firebase app')) {
      return make(
        AiFailureKind.notSetUp,
        'AI is not set up correctly in this build (Firebase '
        'AI Logic). Please report this exact message.',
      );
    }
    if (error is UnsupportedUserLocation ||
        lower.contains('user location is not supported')) {
      return make(
        AiFailureKind.locationUnsupported,
        'AI is not available in your region yet. Smart Notes '
        'still works offline.',
      );
    }
    if (lower.contains('unauthenticated') ||
        lower.contains('401') ||
        lower.contains('sign in')) {
      return make(
        AiFailureKind.signInNeeded,
        'AI needs sign-in first. Sign in with Google in '
        'Settings, then try again.',
      );
    }
    if (lower.contains('not found') ||
        lower.contains('not_found') ||
        lower.contains('404') ||
        lower.contains('no longer available') ||
        lower.contains('is not supported for generatecontent')) {
      return make(
        AiFailureKind.modelUnavailable,
        'This AI model was retired by Google. Please update '
        'the app, or report this exact message.',
      );
    }
    // The SDK wraps most server rejections in ServerException,
    // so its type alone must never mean "busy" — that hid the
    // retired-model 404 behind "AI is busy" (2026-12-19).
    if (lower.contains('server error') ||
        lower.contains('503') ||
        lower.contains('500') ||
        lower.contains('overloaded') ||
        lower.contains('unavailable')) {
      return make(
        AiFailureKind.serverBusy,
        'AI is busy right now. Try again in a minute.',
      );
    }
    debugPrint('AI unknown failure: $raw');
    return make(
      AiFailureKind.unknown,
      'AI could not finish. Check your internet and try again.',
    );
  }

  static void _requireText(String text) {
    if (text.trim().length < 40) {
      throw const AiStudyException(
        AiFailureKind.emptyDocumentText,
        'This document has no readable text for AI. Use '
        'Extract text on it first, then try again.',
      );
    }
  }

  static Future<String> _generate(String prompt) async {
    // Startup init failure must not masquerade as "AI is busy":
    // retry init once, then say plainly that setup is the problem.
    if (!await GoogleAuthService.ensureInitialized()) {
      throw const AiStudyException(
        AiFailureKind.notSetUp,
        'AI is not set up correctly in this build (Firebase '
        'AI Logic). Please report this exact message.',
      );
    }
    AiStudyException? lastFailure;
    for (final modelName in _models) {
      try {
        final model = FirebaseAI.googleAI().generativeModel(model: modelName);
        final response = await model
            .generateContent([Content.text(prompt)])
            .timeout(const Duration(seconds: 45));
        final text = response.text?.trim() ?? '';
        if (text.isEmpty) {
          throw const AiStudyException(
            AiFailureKind.serverBusy,
            'AI returned nothing. Please try again.',
          );
        }
        return text;
      } catch (e) {
        final failure = classifyError(e);
        debugPrint('AI model $modelName failed (${failure.kind.name}): $e');
        lastFailure = failure;
        if (!failure.isRetryable) break;
      }
    }
    throw lastFailure ??
        const AiStudyException(
          AiFailureKind.unknown,
          'AI could not finish. Check your internet and try again.',
        );
  }

  /// Simple-English summary notes from document text.
  static Future<String> generateNotes(String title, String text) async {
    _requireText(text);
    return _generate('''
You are a study assistant for a university student in Pakistan.
Make clear revision notes from the document below, in simple English.

Rules:
- Start with a 2-line summary of what this document is about.
- Then "Key points" as short bullet points (use •).
- Then "Important definitions" if the document defines terms.
- Then "Likely exam focus": 3-5 things an examiner would ask.
- Keep it faithful to the document. Do not invent facts.
- Plain text only, no markdown symbols like # or **.

Document title: $title
Document text:
${_clip(text)}
''');
  }

  /// MCQs with answers + explanations, parsed from strict JSON.
  static Future<List<AiQuizQuestion>> generateQuiz(
    String title,
    String text, {
    int count = 8,
  }) async {
    _requireText(text);
    final raw = await _generate('''
Make a $count-question multiple choice quiz from the document below
for a university student. Questions must be answerable from the
document only.

Reply with ONLY a JSON array, no other text, in exactly this shape:
[{"question":"...","options":["A","B","C","D"],"answerIndex":0,"explanation":"one short sentence"}]

Document title: $title
Document text:
${_clip(text)}
''');
    return parseQuiz(raw);
  }

  /// Viva questions with model answers, parsed from strict JSON.
  static Future<List<AiVivaQuestion>> generateViva(
    String title,
    String text, {
    int count = 8,
  }) async {
    _requireText(text);
    final raw = await _generate('''
Make $count likely viva (oral exam) questions from the document
below, each with a short model answer (2-3 sentences, simple
English) a student can speak.

Reply with ONLY a JSON array, no other text, in exactly this shape:
[{"question":"...","answer":"..."}]

Document title: $title
Document text:
${_clip(text)}
''');
    return parseViva(raw);
  }

  /// Identify subject + document type from a bounded excerpt.
  /// The excerpt is sent for detection only.
  static Future<AiDetection> detectSubjectType({
    required String fileName,
    required String excerpt,
    required List<String> existingSubjects,
  }) async {
    _requireText(excerpt);
    final subjectsList = existingSubjects.isEmpty
        ? '(none yet)'
        : existingSubjects.join(', ');
    final raw = await _generate('''
You organize a university student's documents. Read the excerpt
and identify (1) the academic subject and (2) the document type.

The student's existing subjects: $subjectsList
If the document clearly belongs to one of those, matchedSubject
must be that exact name. Otherwise matchedSubject is null and
subjectName is the detected subject (short, e.g. "Database
Systems", "Software Construction and Development").

Type must be one of: assignment, quiz, lectureSlides, caseStudy,
notes, pastPaper, other.

Reply with ONLY a JSON object, no other text:
{"matchedSubject":null,"subjectName":"...","type":"assignment","confidence":0.9,"reason":"short reason from the content"}

File name: $fileName
Excerpt:
${_clip(excerpt)}
''');
    return parseDetection(raw, existingSubjects);
  }

  @visibleForTesting
  static AiDetection parseDetection(String raw, List<String> existingSubjects) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw Exception('AI detection could not be read.');
    }
    final decoded = jsonDecode(raw.substring(start, end + 1));
    if (decoded is! Map) throw Exception('AI detection could not be read.');
    final subjectName = (decoded['subjectName'] ?? '').toString().trim();
    if (subjectName.isEmpty) {
      throw Exception('AI detection could not be read.');
    }
    var matched = (decoded['matchedSubject'] ?? '').toString().trim();
    if (matched.isEmpty ||
        matched.toLowerCase() == 'null' ||
        !existingSubjects.any(
          (s) => s.toLowerCase() == matched.toLowerCase(),
        )) {
      matched = '';
    } else {
      matched = existingSubjects.firstWhere(
        (s) => s.toLowerCase() == matched.toLowerCase(),
      );
    }
    return AiDetection(
      matchedSubjectName: matched.isEmpty ? null : matched,
      subjectName: subjectName,
      type: DocType.fromName((decoded['type'] ?? '').toString()),
      confidence: ((decoded['confidence'] as num?)?.toDouble() ?? 0.5).clamp(
        0,
        1,
      ),
      reason: (decoded['reason'] ?? '').toString().trim(),
    );
  }

  static List<dynamic> _jsonArray(String raw) {
    final start = raw.indexOf('[');
    final end = raw.lastIndexOf(']');
    if (start < 0 || end <= start) {
      throw Exception('The AI reply could not be read. Please try again.');
    }
    final decoded = jsonDecode(raw.substring(start, end + 1));
    if (decoded is! List || decoded.isEmpty) {
      throw Exception('The AI reply could not be read. Please try again.');
    }
    return decoded;
  }

  @visibleForTesting
  static List<AiQuizQuestion> parseQuiz(String raw) {
    final questions = <AiQuizQuestion>[];
    for (final item in _jsonArray(raw)) {
      if (item is! Map) continue;
      final options = ((item['options'] as List?) ?? [])
          .map((o) => o.toString())
          .toList();
      final answerIndex = (item['answerIndex'] as num?)?.toInt() ?? -1;
      final question = (item['question'] ?? '').toString().trim();
      if (question.isEmpty ||
          options.length < 2 ||
          answerIndex < 0 ||
          answerIndex >= options.length) {
        continue;
      }
      questions.add(
        AiQuizQuestion(
          question: question,
          options: options,
          answerIndex: answerIndex,
          explanation: (item['explanation'] ?? '').toString().trim(),
        ),
      );
    }
    if (questions.isEmpty) {
      throw Exception('The AI quiz could not be read. Please try again.');
    }
    return questions;
  }

  @visibleForTesting
  static List<AiVivaQuestion> parseViva(String raw) {
    final questions = <AiVivaQuestion>[];
    for (final item in _jsonArray(raw)) {
      if (item is! Map) continue;
      final question = (item['question'] ?? '').toString().trim();
      final answer = (item['answer'] ?? '').toString().trim();
      if (question.isEmpty || answer.isEmpty) continue;
      questions.add(AiVivaQuestion(question: question, answer: answer));
    }
    if (questions.isEmpty) {
      throw Exception('The AI viva set could not be read. Please try again.');
    }
    return questions;
  }
}
