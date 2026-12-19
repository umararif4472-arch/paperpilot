/// What kind of study document this is (AI Study OS, v1.11.0).
/// Detected on-device from filename + text; the user can correct
/// it and corrections teach the classifier.
enum DocType {
  assignment('Assignments', 'Assignment'),
  quiz('Quizzes', 'Quiz'),
  lectureSlides('Lecture Slides', 'Lecture Slides'),
  caseStudy('Case Studies', 'Case Study'),
  notes('Notes', 'Notes'),
  pastPaper('Past Papers', 'Past Paper'),
  other('Other', 'Other');

  /// Plural label for sections/tabs.
  final String sectionLabel;

  /// Singular label for one document.
  final String label;
  const DocType(this.sectionLabel, this.label);

  static DocType fromName(String? name) => DocType.values.firstWhere(
    (t) => t.name == name,
    orElse: () => DocType.other,
  );
}

class DocumentModel {
  final String name;
  final String path;
  final int size;
  final DateTime createdAt;

  /// Id of the user-created subject this document is filed under.
  /// Null means Unsorted.
  final String? subjectId;

  /// 'pdf' or 'docx'
  final String kind;

  /// Text recognised from the first page (AI Cam / OCR), when available.
  /// Powers search and subject detection learning.
  final String? ocrText;

  final bool favorite;

  /// Study document type (assignment/quiz/slides/…).
  final DocType docType;

  /// True when auto-organize was not confident about the subject
  /// or type — the Library asks for one-tap confirm/correct.
  final bool needsReview;

  /// Subject name the AI detected from the content when none of
  /// the user's subjects matched. Proposed for one-tap creation;
  /// never created silently (subjects stay user-confirmed).
  final String? suggestedSubjectName;

  /// Short human reason for the detection, e.g.
  /// "Detected: Database Systems — from content".
  final String? detectionReason;

  const DocumentModel({
    required this.name,
    required this.path,
    required this.size,
    required this.createdAt,
    this.subjectId,
    this.kind = 'pdf',
    this.ocrText,
    this.favorite = false,
    this.docType = DocType.other,
    this.needsReview = false,
    this.suggestedSubjectName,
    this.detectionReason,
  });

  DocumentModel copyWith({
    String? name,
    String? path,
    String? subjectId,
    bool clearSubject = false,
    bool? favorite,
    int? size,
    DocType? docType,
    bool? needsReview,
    String? ocrText,
    String? suggestedSubjectName,
    bool clearSuggestion = false,
    String? detectionReason,
  }) {
    return DocumentModel(
      name: name ?? this.name,
      path: path ?? this.path,
      size: size ?? this.size,
      createdAt: createdAt,
      subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
      kind: kind,
      ocrText: ocrText ?? this.ocrText,
      favorite: favorite ?? this.favorite,
      docType: docType ?? this.docType,
      needsReview: needsReview ?? this.needsReview,
      suggestedSubjectName: clearSuggestion
          ? null
          : (suggestedSubjectName ?? this.suggestedSubjectName),
      detectionReason: clearSuggestion
          ? null
          : (detectionReason ?? this.detectionReason),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'path': path,
      'size': size,
      'createdAt': createdAt.toIso8601String(),
      'subjectId': subjectId,
      'kind': kind,
      'ocrText': ocrText,
      'favorite': favorite,
      'docType': docType.name,
      'needsReview': needsReview,
      'suggestedSubjectName': suggestedSubjectName,
      'detectionReason': detectionReason,
    };
  }

  factory DocumentModel.fromJson(Map<String, dynamic> json) {
    return DocumentModel(
      name: json['name'] as String,
      path: json['path'] as String,
      size: json['size'] as int,
      createdAt: DateTime.parse(json['createdAt'] as String),
      subjectId: json['subjectId'] as String?,
      kind: json['kind'] as String? ?? 'pdf',
      ocrText: json['ocrText'] as String?,
      favorite: json['favorite'] as bool? ?? false,
      docType: DocType.fromName(json['docType'] as String?),
      needsReview: json['needsReview'] as bool? ?? false,
      suggestedSubjectName: json['suggestedSubjectName'] as String?,
      detectionReason: json['detectionReason'] as String?,
    );
  }

  bool get isWord => kind == 'docx';

  /// File extension (lowercase, no dot) from the file name.
  String get extension {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(dot + 1).toLowerCase() : kind;
  }

  bool get isImage => const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension);
  bool get isPdf => extension == 'pdf';
  bool get isSpreadsheet => extension == 'xlsx';
  bool get isPresentation => extension == 'pptx';
  bool get isTextFile => const {'txt', 'md', 'csv', 'json'}.contains(extension);

  /// Short human label for badges and subtitles.
  String get typeLabel => switch (extension) {
    'pdf' => 'PDF',
    'docx' => 'Word',
    'xlsx' => 'Excel',
    'pptx' => 'PowerPoint',
    'jpg' || 'jpeg' || 'png' || 'webp' => 'Image',
    'txt' => 'Text',
    'md' => 'Markdown',
    'csv' => 'CSV',
    'json' => 'JSON',
    _ => extension.toUpperCase(),
  };

  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get formattedDate =>
      '${createdAt.day}/${createdAt.month}/${createdAt.year}';
}
