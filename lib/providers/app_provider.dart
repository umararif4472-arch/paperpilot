import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/document_model.dart';
import '../data/models/subject_model.dart';

class AppProvider extends ChangeNotifier {
  static const String _documentsKey = 'paperpilot_documents';
  static const String _subjectsKey = 'paperpilot_subjects';

  static const List<int> subjectColors = [
    0xFF5146E5,
    0xFF0E9F6E,
    0xFFD97706,
    0xFFDB2777,
    0xFF2563EB,
    0xFF7C3AED,
    0xFFDC2626,
    0xFF0F766E,
  ];

  final List<DocumentModel> _documents = [];
  final List<SubjectModel> _subjects = [];
  bool _isLoading = false;

  List<DocumentModel> get documents => List.unmodifiable(_documents);
  List<SubjectModel> get subjects => List.unmodifiable(_subjects);
  bool get isLoading => _isLoading;

  SubjectModel? subjectById(String? id) {
    if (id == null) return null;
    for (final s in _subjects) {
      if (s.id == id) return s;
    }
    return null;
  }

  List<DocumentModel> documentsForSubject(String? subjectId) =>
      _documents.where((d) => d.subjectId == subjectId).toList();

  int get unsortedCount => documentsForSubject(null).length;

  Future<void> loadAll() async {
    _isLoading = true;
    notifyListeners();
    try {
      final prefs = SharedPreferencesAsync();
      final docsData = await prefs.getString(_documentsKey);
      if (docsData != null) {
        final decoded = jsonDecode(docsData) as List<dynamic>;
        _documents
          ..clear()
          ..addAll(
            decoded.map(
              (e) => DocumentModel.fromJson(Map<String, dynamic>.from(e)),
            ),
          );
      }
      final subjectsData = await prefs.getString(_subjectsKey);
      if (subjectsData != null) {
        final decoded = jsonDecode(subjectsData) as List<dynamic>;
        _subjects
          ..clear()
          ..addAll(
            decoded.map(
              (e) => SubjectModel.fromJson(Map<String, dynamic>.from(e)),
            ),
          );
      }
    } catch (e) {
      debugPrint('Could not load PaperPilot data: $e');
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> _saveDocuments() async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString(
      _documentsKey,
      jsonEncode(_documents.map((d) => d.toJson()).toList()),
    );
  }

  Future<void> _saveSubjects() async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString(
      _subjectsKey,
      jsonEncode(_subjects.map((s) => s.toJson()).toList()),
    );
  }

  // --- Subjects (user-created only, never preset) ---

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
    // Documents are not deleted; they fall back to Unsorted.
    for (var i = 0; i < _documents.length; i++) {
      if (_documents[i].subjectId == subject.id) {
        _documents[i] = _documents[i].copyWith(clearSubject: true);
      }
    }
    _subjects.removeWhere((s) => s.id == subject.id);
    await _saveSubjects();
    await _saveDocuments();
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

  // --- Documents / PDF creation ---

  Future<DocumentModel> createPdfFromImages(
    List<XFile> images, {
    String? subjectId,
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
    final directory = await getApplicationDocumentsDirectory();
    final paperPilotDir = Directory('${directory.path}/PaperPilot');
    if (!await paperPilotDir.exists()) {
      await paperPilotDir.create(recursive: true);
    }
    final fileName = 'PaperPilot_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final file = File('${paperPilotDir.path}/$fileName');
    await file.writeAsBytes(await pdf.save());
    final document = DocumentModel(
      name: fileName,
      path: file.path,
      size: await file.length(),
      createdAt: DateTime.now(),
      subjectId: subjectId,
    );
    _documents.insert(0, document);
    await _saveDocuments();
    notifyListeners();
    return document;
  }

  Future<void> deleteDocument(DocumentModel document) async {
    final file = File(document.path);
    if (await file.exists()) await file.delete();
    _documents.removeWhere((d) => d.path == document.path);
    await _saveDocuments();
    notifyListeners();
  }
}
