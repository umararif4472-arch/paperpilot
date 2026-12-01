/// A subject created by the user (Umar's decision, 2026-12-01:
/// subjects are never preset by the app).
///
/// [keywords] is the seed the future on-device classifier learns from:
/// words the user types when creating the subject, plus words learned
/// later from examples and corrections.
class SubjectModel {
  final String id;
  final String name;
  final int colorValue;
  final List<String> keywords;
  final DateTime createdAt;

  const SubjectModel({
    required this.id,
    required this.name,
    required this.colorValue,
    this.keywords = const [],
    required this.createdAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'colorValue': colorValue,
      'keywords': keywords,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory SubjectModel.fromJson(Map<String, dynamic> json) {
    return SubjectModel(
      id: json['id'] as String,
      name: json['name'] as String,
      colorValue: json['colorValue'] as int,
      keywords: (json['keywords'] as List<dynamic>? ?? []).cast<String>(),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
