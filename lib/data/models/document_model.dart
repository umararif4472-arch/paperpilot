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

  const DocumentModel({
    required this.name,
    required this.path,
    required this.size,
    required this.createdAt,
    this.subjectId,
    this.kind = 'pdf',
    this.ocrText,
    this.favorite = false,
  });

  DocumentModel copyWith({
    String? subjectId,
    bool clearSubject = false,
    bool? favorite,
    int? size,
  }) {
    return DocumentModel(
      name: name,
      path: path,
      size: size ?? this.size,
      createdAt: createdAt,
      subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
      kind: kind,
      ocrText: ocrText,
      favorite: favorite ?? this.favorite,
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
