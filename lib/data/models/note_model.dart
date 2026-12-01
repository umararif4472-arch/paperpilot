class NoteModel {
  final String id;
  final String title;
  final String body;
  final String? subjectId;
  final bool pinned;
  final DateTime updatedAt;

  const NoteModel({
    required this.id,
    required this.title,
    required this.body,
    this.subjectId,
    this.pinned = false,
    required this.updatedAt,
  });

  NoteModel copyWith({
    String? title,
    String? body,
    String? subjectId,
    bool clearSubject = false,
    bool? pinned,
    DateTime? updatedAt,
  }) {
    return NoteModel(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      subjectId: clearSubject ? null : (subjectId ?? this.subjectId),
      pinned: pinned ?? this.pinned,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'subjectId': subjectId,
    'pinned': pinned,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory NoteModel.fromJson(Map<String, dynamic> json) => NoteModel(
    id: json['id'] as String,
    title: json['title'] as String,
    body: json['body'] as String? ?? '',
    subjectId: json['subjectId'] as String?,
    pinned: json['pinned'] as bool? ?? false,
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );

  String get preview {
    final text = body.trim().replaceAll('\n', ' ');
    return text.length <= 90 ? text : '${text.substring(0, 90)}…';
  }
}
