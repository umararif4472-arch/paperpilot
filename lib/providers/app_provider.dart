import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/document_model.dart';
import '../data/models/profile_model.dart';
import '../data/models/note_model.dart';
import '../data/models/study_plan_model.dart';
import '../data/models/subject_model.dart';
import '../services/ai_cam_service.dart';
import '../services/ai_study_service.dart';
import '../services/doc_type_classifier.dart';
import '../services/document_rename.dart';
import '../services/pdf_text.dart';
import '../services/docx_service.dart';
import '../services/file_readers.dart';
import '../services/pdf_ops_service.dart';
import '../services/subject_classifier.dart';

class AppProvider extends ChangeNotifier {
  static const String _documentsKey = 'paperpilot_documents';
  static const String _subjectsKey = 'paperpilot_subjects';
  static const String _notesKey = 'paperpilot_notes';
  static const String _learnedKey = 'paperpilot_learned_keywords';
  static const String _profileKey = 'paperpilot_profile';
  static const String _plansKey = 'paperpilot_study_plans';
  static const String _typeLearnedKey = 'paperpilot_learned_type_keywords';
  static const String _premiumKey = 'paperpilot_premium';
  static const String _aiUsageKey = 'paperpilot_ai_usage_count';
  static const String _aiUsageDayKey = 'paperpilot_ai_usage_day';
  static const String _aiUsageTodayKey = 'paperpilot_ai_usage_today';
  static const String _aiDetectDayKey = 'paperpilot_ai_detect_day';
  static const String _aiDetectTodayKey = 'paperpilot_ai_detect_today';

  // Editorial, muted subject tones — no neon, no rainbow cards.
  static const List<int> subjectColors = [
    0xFF17191F, // obsidian
    0xFF8A6D2F, // antique gold
    0xFF5F7263, // sage
    0xFF4A5A6A, // slate
    0xFF7A4A3A, // clay
    0xFF5B4A68, // muted plum
    0xFF3E5C58, // deep teal-grey
    0xFF6B5B3E, // bronze
  ];

  final List<DocumentModel> _documents = [];
  final List<SubjectModel> _subjects = [];
  final List<NoteModel> _notes = [];
  final Map<String, List<String>> _learned = {};
  final Map<DocType, List<String>> _typeLearned = {};
  final List<StudyPlanModel> _plans = [];
  bool _isPremium = false;
  int _aiUsageCount = 0;
  String _aiUsageDay = '';
  int _aiUsageToday = 0;
  String _aiDetectDay = '';
  int _aiDetectToday = 0;
  ProfileModel? _profile;
  bool _isLoading = false;

  List<DocumentModel> get documents => List.unmodifiable(_documents);
  List<SubjectModel> get subjects => List.unmodifiable(_subjects);
  List<NoteModel> get notes {
    final sorted = [..._notes]
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return List.unmodifiable(sorted);
  }

  bool get isLoading => _isLoading;

  ProfileModel? get profile => _profile;
  bool get isSignedIn => _profile != null;

  int get totalSize => _documents.fold(0, (sum, d) => sum + d.size);

  SubjectModel? subjectById(String? id) {
    if (id == null) return null;
    for (final s in _subjects) {
      if (s.id == id) return s;
    }
    return null;
  }

  List<DocumentModel> documentsForSubject(String? subjectId) =>
      _documents.where((d) => d.subjectId == subjectId).toList();

  List<NoteModel> notesForSubject(String? subjectId) =>
      notes.where((n) => n.subjectId == subjectId).toList();

  int get unsortedCount => documentsForSubject(null).length;

  // --- Loading / saving ---

  final Completer<void> _readyCompleter = Completer<void>();

  /// Completes when the first loadAll() finishes — incoming
  /// share/open intents wait for this before importing.
  Future<void> get ready => _readyCompleter.future;

  Future<void> loadAll() async {
    _isLoading = true;
    notifyListeners();
    try {
      final prefs = SharedPreferencesAsync();
      await _loadList(prefs, _documentsKey, (e) {
        _documents
          ..clear()
          ..addAll(
            e.map((x) => DocumentModel.fromJson(Map<String, dynamic>.from(x))),
          );
      });
      await _loadList(prefs, _subjectsKey, (e) {
        _subjects
          ..clear()
          ..addAll(
            e.map((x) => SubjectModel.fromJson(Map<String, dynamic>.from(x))),
          );
      });
      await _loadList(prefs, _notesKey, (e) {
        _notes
          ..clear()
          ..addAll(
            e.map((x) => NoteModel.fromJson(Map<String, dynamic>.from(x))),
          );
      });
      final profileData = await prefs.getString(_profileKey);
      if (profileData != null) {
        _profile = ProfileModel.fromJson(
          Map<String, dynamic>.from(jsonDecode(profileData) as Map),
        );
      }
      await _loadList(prefs, _plansKey, (e) {
        _plans
          ..clear()
          ..addAll(
            e.map((x) => StudyPlanModel.fromJson(Map<String, dynamic>.from(x))),
          );
      });
      final typeLearnedData = await prefs.getString(_typeLearnedKey);
      if (typeLearnedData != null) {
        final decoded = jsonDecode(typeLearnedData) as Map<String, dynamic>;
        _typeLearned
          ..clear()
          ..addAll(
            decoded.map(
              (k, v) => MapEntry(
                DocType.fromName(k),
                (v as List<dynamic>).cast<String>(),
              ),
            ),
          );
      }
      _isPremium = await prefs.getBool(_premiumKey) ?? false;
      _aiUsageCount = await prefs.getInt(_aiUsageKey) ?? 0;
      _aiUsageDay = await prefs.getString(_aiUsageDayKey) ?? '';
      _aiUsageToday = await prefs.getInt(_aiUsageTodayKey) ?? 0;
      _aiDetectDay = await prefs.getString(_aiDetectDayKey) ?? '';
      _aiDetectToday = await prefs.getInt(_aiDetectTodayKey) ?? 0;
      final learnedData = await prefs.getString(_learnedKey);
      if (learnedData != null) {
        final decoded = jsonDecode(learnedData) as Map<String, dynamic>;
        _learned
          ..clear()
          ..addAll(
            decoded.map(
              (k, v) => MapEntry(k, (v as List<dynamic>).cast<String>()),
            ),
          );
      }
    } catch (e) {
      debugPrint('Could not load PaperPilot data: $e');
    }
    _isLoading = false;
    notifyListeners();
    if (!_readyCompleter.isCompleted) _readyCompleter.complete();
  }

  Future<void> _loadList(
    SharedPreferencesAsync prefs,
    String key,
    void Function(List<dynamic>) apply,
  ) async {
    final data = await prefs.getString(key);
    if (data != null) apply(jsonDecode(data) as List<dynamic>);
  }

  Future<void> _save(String key, List<Map<String, dynamic>> items) async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString(key, jsonEncode(items));
  }

  Future<void> _saveDocuments() =>
      _save(_documentsKey, _documents.map((d) => d.toJson()).toList());
  Future<void> _saveSubjects() =>
      _save(_subjectsKey, _subjects.map((s) => s.toJson()).toList());
  Future<void> _saveNotes() =>
      _save(_notesKey, _notes.map((n) => n.toJson()).toList());

  Future<void> _savePlans() =>
      _save(_plansKey, _plans.map((p) => p.toJson()).toList());

  Future<void> _saveTypeLearned() async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString(
      _typeLearnedKey,
      jsonEncode({for (final e in _typeLearned.entries) e.key.name: e.value}),
    );
  }

  Future<void> _saveLearned() async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString(_learnedKey, jsonEncode(_learned));
  }

  Future<Directory> _paperPilotDir() async {
    final directory = await getApplicationDocumentsDirectory();
    final dir = Directory('${directory.path}/PaperPilot');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<DocumentModel> _registerFile(
    File file, {
    required String kind,
    String? subjectId,
    String? ocrText,
    String? displayName,
    DocType docType = DocType.other,
    bool needsReview = false,
    String? suggestedSubjectName,
    String? detectionReason,
  }) async {
    final document = DocumentModel(
      name: displayName ?? file.path.split('/').last,
      path: file.path,
      size: await file.length(),
      createdAt: DateTime.now(),
      subjectId: subjectId,
      kind: kind,
      ocrText: ocrText,
      docType: docType,
      needsReview: needsReview,
      suggestedSubjectName: suggestedSubjectName,
      detectionReason: detectionReason,
    );
    _documents.insert(0, document);
    await _saveDocuments();
    notifyListeners();
    return document;
  }

  // --- Subjects ---

  Future<SubjectModel> createSubject({
    required String name,
    List<String> keywords = const [],
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw Exception('Subject name cannot be empty.');
    final exists = _subjects.any(
      (s) => s.name.toLowerCase() == trimmed.toLowerCase(),
    );
    if (exists) throw Exception('A subject with this name already exists.');
    final subject = SubjectModel(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: trimmed,
      colorValue: subjectColors[_subjects.length % subjectColors.length],
      keywords: keywords
          .map((k) => k.trim().toLowerCase())
          .where((k) => k.isNotEmpty)
          .toList(),
      createdAt: DateTime.now(),
    );
    _subjects.add(subject);
    await _saveSubjects();
    notifyListeners();
    return subject;
  }

  Future<void> deleteSubject(SubjectModel subject) async {
    for (var i = 0; i < _documents.length; i++) {
      if (_documents[i].subjectId == subject.id) {
        _documents[i] = _documents[i].copyWith(clearSubject: true);
      }
    }
    for (var i = 0; i < _notes.length; i++) {
      if (_notes[i].subjectId == subject.id) {
        _notes[i] = _notes[i].copyWith(clearSubject: true);
      }
    }
    _subjects.removeWhere((s) => s.id == subject.id);
    _learned.remove(subject.id);
    _plans.removeWhere((plan) => plan.subjectId == subject.id);
    await _savePlans();
    await _saveSubjects();
    await _saveDocuments();
    await _saveNotes();
    await _saveLearned();
    notifyListeners();
  }

  Future<void> assignSubject(DocumentModel doc, String? subjectId) async {
    final index = _documents.indexWhere((d) => d.path == doc.path);
    if (index == -1) return;
    _documents[index] = subjectId == null
        ? _documents[index].copyWith(clearSubject: true)
        : _documents[index].copyWith(subjectId: subjectId);
    await _saveDocuments();
    notifyListeners();
  }

  // --- Auto-organize: detection + learning ---

  SubjectSuggestion? suggestSubject(String ocrText) {
    final corpus = <String, String>{};
    for (final s in _subjects) {
      corpus[s.id] = documentsForSubject(s.id)
          .map((d) => d.ocrText ?? '')
          .join(' ');
    }
    return SubjectClassifier.suggest(
      text: ocrText,
      subjects: _subjects,
      learnedKeywords: _learned,
      corpusBySubject: corpus,
    );
  }

  /// Called whenever a user files a document under a subject.
  /// The top words of its OCR text become that subject's learned
  /// keywords, so detection improves for this user over time.
  Future<void> learnFromFiling(String? subjectId, String ocrText) async {
    if (subjectId == null || ocrText.trim().isEmpty) return;
    final top = SubjectClassifier.topWords(ocrText);
    if (top.isEmpty) return;
    final existing = _learned[subjectId] ?? <String>[];
    _learned[subjectId] = {...existing, ...top}.take(60).toList();
    await _saveLearned();
  }

  /// Directory (as path) where produced PDFs are written by tools.
  Future<String> paperPilotDirPath() async => (await _paperPilotDir()).path;

  /// Registers a PDF produced by a tool (merge/split/compress/reorder).
  /// File types the universal opener can read (Phase A).
  static const supportedImportExtensions = {
    'pdf',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'docx',
    'xlsx',
    'pptx',
    'txt',
    'md',
    'csv',
    'json',
  };

  static String extensionOf(String path) {
    final name = path.split('/').last;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
  }

  /// Imports an existing file into the library: chunk-copies it
  /// into the PaperPilot folder reporting REAL progress (bytes
  /// copied / total bytes), then reports an indeterminate phase
  /// while the document is registered (organizing). Unsupported
  /// types fail honestly with a clear message.
  Future<DocumentModel> importPdfFile(
    File source, {
    void Function(double? progress)? onProgress,
  }) async {
    if (!await source.exists()) {
      throw Exception('That file could not be read.');
    }
    final ext = extensionOf(source.path);
    if (!supportedImportExtensions.contains(ext)) {
      throw Exception(
        'PaperPilot can\'t open ${ext.isEmpty ? 'this file' : '.$ext'} yet.',
      );
    }
    final dir = await _paperPilotDir();
    final baseName = source.path.split('/').last;
    var target = File('${dir.path}/$baseName');
    var counter = 1;
    while (await target.exists()) {
      counter++;
      final dot = baseName.lastIndexOf('.');
      final stem = dot > 0 ? baseName.substring(0, dot) : baseName;
      final ext = dot > 0 ? baseName.substring(dot) : '';
      target = File('${dir.path}/${stem}_$counter$ext');
    }
    final total = await source.length();
    final sink = target.openWrite();
    var copied = 0;
    try {
      await for (final chunk in source.openRead()) {
        sink.add(chunk);
        copied += chunk.length;
        if (total > 0) onProgress?.call(copied / total);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    onProgress?.call(null); // organizing (indeterminate)
    final organized = await _autoOrganize(target, ext);
    return _registerFile(
      target,
      kind: ext,
      subjectId: organized.subjectId,
      ocrText: organized.textSnippet,
      docType: organized.type,
      needsReview: organized.needsReview,
      suggestedSubjectName: organized.suggestedSubjectName,
      detectionReason: organized.detectionReason,
    );
  }

  /// AI Study OS auto-organize: detect subject (existing
  /// cold-start learning) + document type from filename and
  /// extracted text. Confident detections file automatically;
  /// anything unsure lands in Unsorted with needsReview so the
  /// Library can ask for one-tap confirm/correct. PDFs and
  /// images use filename + any OCR text (no silent heavy OCR).
  Future<
    ({
      String? subjectId,
      DocType type,
      bool needsReview,
      String? textSnippet,
      String? suggestedSubjectName,
      String? detectionReason,
    })
  >
  _autoOrganize(File file, String ext) async {
    final name = file.path.split('/').last;
    var text = '';
    try {
      final bytes = await file.readAsBytes();
      text = switch (ext) {
        'docx' => docxToText(bytes),
        'pptx' => pptxSlides(bytes).map((s) => s.text).join('\n'),
        'xlsx' => xlsxSheets(
          bytes,
        ).map((s) => s.rows.expand((r) => r).join(' ')).join('\n'),
        'txt' || 'md' || 'csv' || 'json' => decodeTextFile(bytes),
        // Embedded PDF text first (v1.13.2): instant and exact.
        // Garbled custom-font extraction falls through to OCR.
        'pdf' => () {
          final embedded = extractPdfText(bytes);
          return pdfTextLooksReadable(embedded) ? embedded : '';
        }(),
        _ => '',
      };
      if (text.trim().isEmpty && (ext == 'pdf' || _isImageExt(ext))) {
        text = await _ocrExcerpt(file, ext);
      }
    } catch (e) {
      debugPrint('Auto-organize text extraction failed: $e');
    }
    final signal = '$name\n$text';
    final subjectSuggestion = suggestSubject(signal);
    final typeSuggestion = DocTypeClassifier.suggest(
      fileName: name,
      text: text,
      extension: ext,
      learnedKeywords: _typeLearned,
    );
    final subjectConfident =
        subjectSuggestion != null && subjectSuggestion.confidence >= 0.55;
    var subjectId = subjectConfident ? subjectSuggestion.subject.id : null;
    var type = typeSuggestion.confident ? typeSuggestion.type : DocType.other;
    String? suggestedSubjectName;
    String? detectionReason;

    // AI reads the document when keywords are unsure (Umar,
    // 2026-12-15). Bounded excerpt, sent for detection only.
    // Free users get a daily detection allowance; Premium
    // raises it. Offline/no quota -> keyword result stands,
    // honestly labelled by the needs-review banner.
    if (subjectId == null && text.trim().length >= 80 && _canAiDetect()) {
      try {
        final detection = await AiStudyService.detectSubjectType(
          fileName: name,
          excerpt: text.trim().substring(0, text.trim().length.clamp(0, 6000)),
          existingSubjects: _subjects.map((s) => s.name).toList(),
        );
        await _recordAiDetect();
        if (type == DocType.other && detection.type != DocType.other) {
          type = detection.type;
        }
        detectionReason =
            'Detected: ${detection.subjectName} — from content'
            '${detection.reason.isEmpty ? '' : ' (${detection.reason})'}';
        if (detection.matchedSubjectName != null &&
            detection.confidence >= 0.6) {
          subjectId = _subjects
              .firstWhere(
                (s) =>
                    s.name.toLowerCase() ==
                    detection.matchedSubjectName!.toLowerCase(),
              )
              .id;
        } else {
          suggestedSubjectName = detection.subjectName;
        }
      } catch (e) {
        debugPrint('AI subject detection unavailable: $e');
      }
    }

    final snippet = text.trim().isEmpty
        ? null
        : text.trim().substring(0, text.trim().length.clamp(0, 4000));
    return (
      subjectId: subjectId,
      type: type,
      needsReview: subjectId == null || type == DocType.other,
      textSnippet: snippet,
      suggestedSubjectName: suggestedSubjectName,
      detectionReason: detectionReason,
    );
  }

  /// Daily AI subject-detection allowance: core organize stays
  /// free within a cap; Premium raises it.
  int get aiDetectDailyCap => _isPremium ? 30 : 10;

  int get aiDetectToday => _aiDetectDay == _todayKey() ? _aiDetectToday : 0;

  bool _canAiDetect() => aiDetectToday < aiDetectDailyCap;

  Future<void> _recordAiDetect() async {
    final today = _todayKey();
    _aiDetectToday = _aiDetectDay == today ? _aiDetectToday + 1 : 1;
    _aiDetectDay = today;
    _aiUsageCount++;
    final prefs = SharedPreferencesAsync();
    await prefs.setString(_aiDetectDayKey, _aiDetectDay);
    await prefs.setInt(_aiDetectTodayKey, _aiDetectToday);
    await prefs.setInt(_aiUsageKey, _aiUsageCount);
  }

  static bool _isImageExt(String ext) =>
      const {'jpg', 'jpeg', 'png', 'webp'}.contains(ext);

  /// OCR the first pages of a PDF (or the image itself) so AI
  /// detection can read it. Best-effort with a timeout; empty
  /// string when unavailable.
  Future<String> _ocrExcerpt(File file, String ext) async {
    if (!AiCamService.isSupported) return '';
    try {
      if (ext != 'pdf') {
        final outcome = await AiCamService.extractTextDetailed(file.path)
            .timeout(const Duration(seconds: 20));
        return outcome.text;
      }
      final dir = await _paperPilotDir();
      final pages = await PdfOpsService.renderPages(
        inputPath: file.path,
        outputDir:
            '${dir.path}/detect_${DateTime.now().millisecondsSinceEpoch}',
      ).timeout(const Duration(seconds: 30));
      final buffer = StringBuffer();
      for (final page in pages.take(2)) {
        final outcome = await AiCamService.extractTextDetailed(page)
            .timeout(const Duration(seconds: 20));
        buffer.writeln(outcome.text);
        if (buffer.length > 6000) break;
      }
      return buffer.toString();
    } catch (e) {
      debugPrint('OCR excerpt for detection failed: $e');
      return '';
    }
  }

  /// Documents waiting for one-tap confirm/correct.
  List<DocumentModel> get needsReviewDocuments =>
      _documents.where((d) => d.needsReview).toList();

  List<DocumentModel> documentsForType(DocType type, {String? subjectId}) =>
      _documents
          .where(
            (d) =>
                d.docType == type &&
                (subjectId == null || d.subjectId == subjectId),
          )
          .toList();

  /// Confirm/correct a document's subject + type. Corrections
  /// teach both classifiers (subject keywords + type keywords
  /// from the filename), like the existing subject learning.
  Future<void> organizeDocument(
    DocumentModel doc, {
    required String? subjectId,
    required DocType type,
  }) async {
    final index = _documents.indexWhere((d) => d.path == doc.path);
    if (index == -1) return;
    _documents[index] = _documents[index].copyWith(
      subjectId: subjectId,
      clearSubject: subjectId == null,
      docType: type,
      needsReview: false,
      clearSuggestion: true,
    );
    await _saveDocuments();
    notifyListeners();
    await learnFromFiling(subjectId, doc.ocrText ?? doc.name);
    if (type != DocType.other) {
      final words = SubjectClassifier.topWords(doc.name, count: 4);
      final existing = _typeLearned[type] ?? <String>[];
      _typeLearned[type] = {...existing, ...words}.take(40).toList();
      await _saveTypeLearned();
    }
  }

  // --- Study planner ---

  List<StudyPlanModel> get studyPlans => List.unmodifiable(_plans);

  StudyPlanModel? planForSubject(String subjectId) {
    for (final plan in _plans) {
      if (plan.subjectId == subjectId) return plan;
    }
    return null;
  }

  Future<StudyPlanModel> createOrUpdatePlan({
    required String subjectId,
    required DateTime examDate,
  }) async {
    final existing = planForSubject(subjectId);
    final StudyPlanModel plan;
    if (existing != null) {
      plan = existing.copyWith(examDate: examDate);
      _plans[_plans.indexOf(existing)] = plan;
    } else {
      plan = StudyPlanModel(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        subjectId: subjectId,
        examDate: examDate,
        createdAt: DateTime.now(),
      );
      _plans.add(plan);
    }
    await _savePlans();
    notifyListeners();
    return plan;
  }

  Future<void> deletePlan(StudyPlanModel plan) async {
    _plans.removeWhere((p) => p.id == plan.id);
    await _savePlans();
    notifyListeners();
  }

  Future<void> toggleStudyTask(StudyPlanModel plan, String taskId) async {
    final index = _plans.indexWhere((p) => p.id == plan.id);
    if (index == -1) return;
    final done = {..._plans[index].doneTaskIds};
    if (!done.remove(taskId)) done.add(taskId);
    _plans[index] = _plans[index].copyWith(doneTaskIds: done);
    await _savePlans();
    notifyListeners();
  }

  // --- Premium (freemium model) ---
  // All toolkit features are free. AI study features are
  // Premium. No real billing yet (Play Billing is a later
  // phase); the flag is local so the gate can be tested.

  bool get isPremium => _isPremium;

  /// AI feature uses so far — kept countable for future
  /// free-tier limits.
  int get aiUsageCount => _aiUsageCount;

  /// Daily AI generation cap. The free Gemini tier is shared
  /// across the whole project, so one device is capped at a
  /// sensible 20 generations a day (Premium included) until
  /// billing/limits are revisited at launch.
  static const int aiDailyCap = 20;

  static String _todayKey() =>
      DateTime.now().toIso8601String().substring(0, 10);

  int get aiUsageToday => _aiUsageDay == _todayKey() ? _aiUsageToday : 0;

  bool get aiCapReached => aiUsageToday >= aiDailyCap;

  Future<void> setPremiumForTesting(bool value) async {
    _isPremium = value;
    final prefs = SharedPreferencesAsync();
    await prefs.setBool(_premiumKey, value);
    notifyListeners();
  }

  Future<void> recordAiUse() async {
    _aiUsageCount++;
    final today = _todayKey();
    _aiUsageToday = _aiUsageDay == today ? _aiUsageToday + 1 : 1;
    _aiUsageDay = today;
    final prefs = SharedPreferencesAsync();
    await prefs.setInt(_aiUsageKey, _aiUsageCount);
    await prefs.setString(_aiUsageDayKey, _aiUsageDay);
    await prefs.setInt(_aiUsageTodayKey, _aiUsageToday);
    notifyListeners();
  }

  /// Re-reads a document's size after an in-place edit.
  Future<void> refreshDocument(DocumentModel doc) async {
    final index = _documents.indexWhere((d) => d.path == doc.path);
    if (index == -1) return;
    final file = File(doc.path);
    if (await file.exists()) {
      _documents[index] = _documents[index].copyWith(size: await file.length());
      await _saveDocuments();
      notifyListeners();
    }
  }

  /// Registers an externally produced file (converter/editor
  /// output) that already lives inside the PaperPilot folder.
  Future<DocumentModel> registerExistingFile(
    String path, {
    String? displayName,
    String? subjectId,
    DocType docType = DocType.other,
  }) async {
    final ext = extensionOf(path);
    return _registerFile(
      File(path),
      kind: ext,
      displayName: displayName,
      subjectId: subjectId,
      docType: docType,
    );
  }

  Future<String> newOutputPath(String fileName) async {
    final dir = await _paperPilotDir();
    var target = File('${dir.path}/$fileName');
    var counter = 1;
    while (await target.exists()) {
      counter++;
      final dot = fileName.lastIndexOf('.');
      final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
      final ext = dot > 0 ? fileName.substring(dot) : '';
      target = File('${dir.path}/${stem}_$counter$ext');
    }
    return target.path;
  }

  Future<DocumentModel> registerProducedPdf(
    String path, {
    required String displayName,
    String? subjectId,
  }) {
    return _registerFile(
      File(path),
      kind: 'pdf',
      subjectId: subjectId,
      displayName: displayName,
    );
  }

  // --- Profile & sign-in (all on-device) ---

  Future<void> _saveProfile() async {
    final prefs = SharedPreferencesAsync();
    if (_profile == null) {
      await prefs.remove(_profileKey);
    } else {
      await prefs.setString(_profileKey, jsonEncode(_profile!.toJson()));
    }
    notifyListeners();
  }

  static String _hashPassword(String roll, String password) =>
      sha256.convert(utf8.encode('$roll::$password')).toString();

  /// Creates a local CMS-pattern profile. Format-checked only —
  /// no university server verifies this.
  Future<String?> cmsSignUp({
    required String name,
    required String rollNumber,
    required String password,
  }) async {
    final roll = ProfileModel.normalizeRoll(rollNumber);
    if (name.trim().isEmpty) return 'Please enter your name.';
    if (!ProfileModel.isValidRoll(roll)) {
      return 'Roll number must look like F24-BSSE-0072.';
    }
    if (password.length < 6) {
      return 'Password must be at least 6 characters.';
    }
    _profile = ProfileModel(
      name: name.trim(),
      rollNumber: roll,
      authType: 'cms',
      passwordHash: _hashPassword(roll, password),
    );
    await _saveProfile();
    return null;
  }

  Future<String?> cmsSignIn({
    required String rollNumber,
    required String password,
  }) async {
    final roll = ProfileModel.normalizeRoll(rollNumber);
    final existing = _profile;
    if (existing == null || existing.authType != 'cms') {
      return 'No CMS profile on this device yet — create one first.';
    }
    if (existing.rollNumber != roll) return 'Roll number not found.';
    if (existing.passwordHash != _hashPassword(roll, password)) {
      return 'Wrong password.';
    }
    notifyListeners();
    return null;
  }

  bool get hasCmsProfile => _profile != null && _profile!.authType == 'cms';

  Future<void> setGoogleProfile({
    required String name,
    required String email,
    String? photoUrl,
  }) async {
    _profile = ProfileModel(
      name: name,
      rollNumber: _profile?.rollNumber,
      email: email,
      photoUrl: photoUrl,
      authType: 'google',
    );
    await _saveProfile();
  }

  Future<String?> updateRollNumber(String rollNumber) async {
    final roll = ProfileModel.normalizeRoll(rollNumber);
    if (!ProfileModel.isValidRoll(roll)) {
      return 'Roll number must look like F24-BSSE-0072.';
    }
    _profile = _profile?.copyWith(rollNumber: roll);
    await _saveProfile();
    return null;
  }

  Future<void> updateProfileName(String name) async {
    if (name.trim().isEmpty) return;
    _profile = _profile?.copyWith(name: name.trim());
    await _saveProfile();
  }

  Future<void> signOut() async {
    _profile = null;
    await _saveProfile();
  }

  // --- Subjects: edit ---

  Future<void> updateSubject(
    SubjectModel subject, {
    required String name,
    required List<String> keywords,
  }) async {
    final i = _subjects.indexWhere((s) => s.id == subject.id);
    if (i < 0) return;
    _subjects[i] = SubjectModel(
      id: subject.id,
      name: name.trim(),
      keywords: keywords
          .map((k) => k.trim().toLowerCase())
          .where((k) => k.isNotEmpty)
          .toList(),
      colorValue: subject.colorValue,
      createdAt: subject.createdAt,
    );
    await _saveSubjects();
    notifyListeners();
  }

  // --- Documents ---

  Future<DocumentModel> createPdfFromImages(
    List<XFile> images, {
    String? subjectId,
    String? ocrText,
  }) async {
    if (images.isEmpty) throw Exception('Please select at least one image.');
    final pdf = pw.Document();
    for (final image in images) {
      final bytes = await image.readAsBytes();
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(20),
          build: (_) => pw.Center(
            child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain),
          ),
        ),
      );
    }
    final dir = await _paperPilotDir();
    final fileName = 'PaperPilot_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(await pdf.save());
    final doc = await _registerFile(
      file,
      kind: 'pdf',
      subjectId: subjectId,
      ocrText: ocrText,
    );
    await learnFromFiling(subjectId, ocrText ?? '');
    return doc;
  }

  /// Registers a scanned PDF/image set produced by the AI Cam.
  Future<DocumentModel> registerScanned({
    String? pdfPath,
    required List<String> imagePaths,
    String? subjectId,
    String? ocrText,
  }) async {
    final dir = await _paperPilotDir();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    if (pdfPath != null) {
      final target = File('${dir.path}/Scan_$stamp.pdf');
      await File(pdfPath).copy(target.path);
      final doc = await _registerFile(
        target,
        kind: 'pdf',
        subjectId: subjectId,
        ocrText: ocrText,
      );
      await learnFromFiling(subjectId, ocrText ?? '');
      return doc;
    }
    return createPdfFromImages(
      imagePaths.map((p) => XFile(p)).toList(),
      subjectId: subjectId,
      ocrText: ocrText,
    );
  }

  Future<DocumentModel> createPdfFromText({
    required String title,
    required String body,
    String? subjectId,
    DocType docType = DocType.other,
  }) async {
    final pdf = pw.Document();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => [
          pw.Text(
            title,
            style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 16),
          ...body
              .split('\n')
              .map(
                (line) => pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Text(line, style: const pw.TextStyle(fontSize: 12)),
                ),
              ),
        ],
      ),
    );
    final dir = await _paperPilotDir();
    final safeTitle = _safeFileName(title);
    final file = File(
      '${dir.path}/${safeTitle}_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    await file.writeAsBytes(await pdf.save());
    return _registerFile(
      file,
      kind: 'pdf',
      subjectId: subjectId,
      displayName: '$safeTitle.pdf',
      docType: docType,
    );
  }

  Future<DocumentModel> createWordFromText({
    required String title,
    required String body,
    String? subjectId,
  }) async {
    final dir = await _paperPilotDir();
    final safeTitle = _safeFileName(title);
    final file = File(
      '${dir.path}/${safeTitle}_${DateTime.now().millisecondsSinceEpoch}.docx',
    );
    await file.writeAsBytes(DocxService.create(title: title, body: body));
    return _registerFile(
      file,
      kind: 'docx',
      subjectId: subjectId,
      displayName: '$safeTitle.docx',
    );
  }

  String _safeFileName(String title) {
    final cleaned = title
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
        .replaceAll(RegExp(r'\s+'), '_');
    return cleaned.isEmpty ? 'Document' : cleaned;
  }

  Future<void> toggleFavorite(DocumentModel document) async {
    final index = _documents.indexWhere((d) => d.path == document.path);
    if (index == -1) return;
    _documents[index] = _documents[index].copyWith(
      favorite: !document.favorite,
    );
    await _saveDocuments();
    notifyListeners();
  }

  List<DocumentModel> get favorites =>
      _documents.where((d) => d.favorite).toList();

  /// Renames a document (v1.13.2): validates the new name
  /// (extension preserved, no path separators), renames the file
  /// on disk in the same folder, then updates + persists the
  /// model so Library/Home/Study all refresh via notifyListeners.
  /// Throws a short human [Exception] on any problem and leaves
  /// the document untouched in that case.
  Future<DocumentModel> renameDocument(
    DocumentModel document,
    String newName,
  ) async {
    final index = _documents.indexWhere((d) => d.path == document.path);
    if (index == -1) {
      throw Exception('That document is no longer in your library.');
    }
    final current = _documents[index];
    final fileName = DocumentRename.validatedFileName(current.name, newName);
    if (fileName == current.name) return current;
    final source = File(current.path);
    if (!await source.exists()) {
      throw Exception(
        'The file for "${current.name}" could not be found on this '
        'device, so it cannot be renamed.',
      );
    }
    final dir = source.parent.path;
    final targetPath = '$dir/$fileName';
    final caseOnlyRename =
        targetPath.toLowerCase() == current.path.toLowerCase();
    if (!caseOnlyRename &&
        (_documents.any((d) => d.path == targetPath) ||
            await File(targetPath).exists())) {
      throw Exception('A file with this name already exists.');
    }
    final File renamed;
    if (caseOnlyRename && targetPath != current.path) {
      // Case-insensitive filesystems refuse a direct case-only
      // rename; go through a temporary name.
      final temp = await source.rename(
        '$dir/.paperpilot_rename_${DateTime.now().microsecondsSinceEpoch}',
      );
      renamed = await temp.rename(targetPath);
    } else {
      renamed = await source.rename(targetPath);
    }
    final updated = current.copyWith(name: fileName, path: renamed.path);
    _documents[index] = updated;
    await _saveDocuments();
    notifyListeners();
    return updated;
  }

  Future<void> deleteDocument(DocumentModel document) async {
    final file = File(document.path);
    if (await file.exists()) await file.delete();
    _documents.removeWhere((d) => d.path == document.path);
    await _saveDocuments();
    notifyListeners();
  }

  // --- Notes ---

  Future<NoteModel> saveNote({
    String? id,
    required String title,
    required String body,
    String? subjectId,
  }) async {
    if (id == null) {
      final note = NoteModel(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        title: title.trim().isEmpty ? 'Untitled note' : title.trim(),
        body: body,
        subjectId: subjectId,
        updatedAt: DateTime.now(),
      );
      _notes.add(note);
      await _saveNotes();
      notifyListeners();
      return note;
    }
    final index = _notes.indexWhere((n) => n.id == id);
    final updated = _notes[index].copyWith(
      title: title.trim().isEmpty ? 'Untitled note' : title.trim(),
      body: body,
      subjectId: subjectId,
      clearSubject: subjectId == null,
      updatedAt: DateTime.now(),
    );
    _notes[index] = updated;
    await _saveNotes();
    notifyListeners();
    return updated;
  }

  Future<void> togglePinNote(NoteModel note) async {
    final index = _notes.indexWhere((n) => n.id == note.id);
    if (index == -1) return;
    _notes[index] = _notes[index].copyWith(pinned: !note.pinned);
    await _saveNotes();
    notifyListeners();
  }

  Future<void> deleteNote(NoteModel note) async {
    _notes.removeWhere((n) => n.id == note.id);
    await _saveNotes();
    notifyListeners();
  }
}
