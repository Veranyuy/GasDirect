/// A row of `admin_users`: who may open the Admin Panel, and with what role.
class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.role,
    this.isActive = true,
    this.addedBy,
    this.createdAt,
  });

  final String id;
  final String email;

  /// `super_admin` or `admin`.
  final String role;
  final bool isActive;
  final String? addedBy;
  final DateTime? createdAt;

  bool get isSuperAdmin => role == 'super_admin';

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
        id: json['id'] as String? ?? '',
        email: (json['email'] as String? ?? '').toLowerCase(),
        role: json['role'] as String? ?? 'admin',
        isActive: json['is_active'] as bool? ?? false,
        addedBy: json['added_by'] as String?,
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      );
}

/// The signed-in admin, as returned by the `admin_session()` RPC.
///
/// It deliberately carries no screen name or personal data: the role is all the
/// app needs to decide what to show.
class AdminIdentity {
  const AdminIdentity({required this.email, required this.role});

  final String email;
  final String role;

  bool get isSuperAdmin => role == 'super_admin';

  factory AdminIdentity.fromJson(Map<String, dynamic> json) => AdminIdentity(
        email: (json['email'] as String? ?? '').toLowerCase(),
        role: json['role'] as String? ?? 'admin',
      );
}
