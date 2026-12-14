/// A revision plan for one subject's exam (AI Study OS).
///
/// The day-by-day tasks are generated deterministically from the
/// subject's documents (see StudyPlanner), so only the plan
/// settings and the completed task ids are stored.
class StudyPlanModel {
  final String id;
  final String subjectId;
  final DateTime examDate;
  final DateTime createdAt;

  /// Ids of completed tasks ('yyyy-mm-dd|docPath|kind').
  final Set<String> doneTaskIds;

  const StudyPlanModel({
    required this.id,
    required this.subjectId,
    required this.examDate,
    required this.createdAt,
    this.doneTaskIds = const {},
  });

  StudyPlanModel copyWith({DateTime? examDate, Set<String>? doneTaskIds}) {
    return StudyPlanModel(
      id: id,
      subjectId: subjectId,
      examDate: examDate ?? this.examDate,
      createdAt: createdAt,
      doneTaskIds: doneTaskIds ?? this.doneTaskIds,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'subjectId': subjectId,
    'examDate': examDate.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
    'doneTaskIds': doneTaskIds.toList(),
  };

  factory StudyPlanModel.fromJson(Map<String, dynamic> json) {
    return StudyPlanModel(
      id: json['id'] as String,
      subjectId: json['subjectId'] as String,
      examDate: DateTime.parse(json['examDate'] as String),
      createdAt: DateTime.parse(json['createdAt'] as String),
      doneTaskIds: ((json['doneTaskIds'] as List<dynamic>?) ?? [])
          .cast<String>()
          .toSet(),
    );
  }
}
