class AppUser {
  final int userId;
  final String name;
  final String email;
  final String identifier;
  final String role; // student, faculty, maintenance_staff, authority, admin
  final String? status;

  AppUser({
    required this.userId,
    required this.name,
    required this.email,
    required this.identifier,
    required this.role,
    this.status,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      userId: json['user_id'] as int,
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      identifier: json['identifier'] as String? ?? '',
      role: json['role'] as String? ?? 'student',
      status: json['status'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'name': name,
    'email': email,
    'identifier': identifier,
    'role': role,
    'status': status,
  };

  bool get isStudent => role == 'student';
  bool get isFaculty => role == 'faculty';
  bool get isStaff => role == 'maintenance_staff';
  bool get isAuthority => role == 'authority';
  bool get isAdmin => role == 'admin';

  bool get canCreateComplaint => isStudent || isFaculty;
  bool get canUpdateStatus => isStaff || isAdmin;
  bool get canAssign => isAuthority || isAdmin;
  bool get canViewAnalytics => isAuthority || isAdmin;
}

