class DocumentModel {
  final String name;
  final String path;
  final int size;
  final DateTime createdAt;

  /// Id of the user-created subject this document is filed under.
  /// Null means Unsorted. Added in MVP 1 so auto-organize (Milestone 3)
  /// does not need a storage migration.
  final String? subjectId;

  const DocumentModel({
    required this.name,
    required this.path,
    required this.size,
    required this.createdAt,
    this.subjectId,
  });

  DocumentModel copyWith({String? subjectId, bool clearSubject = false}) {
    return DocumentModel(
      name: name,
      path: path,
      size: size,
      createdAt: createdAt,
      subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'path': path,
      'size': size,
      'createdAt': createdAt.toIso8601String(),
      'subjectId': subjectId,
    };
  }

  factory DocumentModel.fromJson(Map<String, dynamic> json) {
    return DocumentModel(
      name: json['name'] as String,
      path: json['path'] as String,
      size: json['size'] as int,
      createdAt: DateTime.parse(json['createdAt'] as String),
      subjectId: json['subjectId'] as String?,
    );
  }

  String get formattedSize {
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String get formattedDate =>
      '${createdAt.day}/${createdAt.month}/${createdAt.year}';
}
