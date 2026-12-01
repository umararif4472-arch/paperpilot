/// The signed-in user's profile. Stored ONLY on this device.
/// [authType] is 'google' (real Firebase identity) or 'cms'
/// (local university-pattern profile — format-checked only,
/// there is no Riphah CMS server to verify against).
class ProfileModel {
  final String name;
  final String? rollNumber;
  final String? email;
  final String? photoUrl;
  final String authType;
  final String? passwordHash;

  const ProfileModel({
    required this.name,
    this.rollNumber,
    this.email,
    this.photoUrl,
    required this.authType,
    this.passwordHash,
  });

  bool get isGoogle => authType == 'google';

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'P';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  ProfileModel copyWith({
    String? name,
    String? rollNumber,
    String? email,
    String? photoUrl,
  }) {
    return ProfileModel(
      name: name ?? this.name,
      rollNumber: rollNumber ?? this.rollNumber,
      email: email ?? this.email,
      photoUrl: photoUrl ?? this.photoUrl,
      authType: authType,
      passwordHash: passwordHash,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'rollNumber': rollNumber,
    'email': email,
    'photoUrl': photoUrl,
    'authType': authType,
    'passwordHash': passwordHash,
  };

  factory ProfileModel.fromJson(Map<String, dynamic> json) => ProfileModel(
    name: json['name'] as String? ?? 'Student',
    rollNumber: json['rollNumber'] as String?,
    email: json['email'] as String?,
    photoUrl: json['photoUrl'] as String?,
    authType: json['authType'] as String? ?? 'cms',
    passwordHash: json['passwordHash'] as String?,
  );

  /// University CMS roll pattern, e.g. F24-BSSE-0072:
  /// session letter + 2 digits, dash, program code, dash, 4 digits.
  static final RegExp rollPattern = RegExp(r'^[A-Z]\d{2}-[A-Z]{2,6}-\d{4}$');

  static bool isValidRoll(String input) =>
      rollPattern.hasMatch(input.trim().toUpperCase());

  static String normalizeRoll(String input) => input.trim().toUpperCase();
}
