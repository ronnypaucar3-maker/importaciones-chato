import 'user_roles.dart';

class UserProfile {
  const UserProfile({
    required this.displayName,
    required this.role,
    required this.active,
    this.deleted = false,
    this.serverVerified = true,
  });

  final String? displayName;
  final String? role;
  final bool active;
  final bool deleted;
  final bool serverVerified;

  factory UserProfile.fromMap(
    Map<String, dynamic> data, {
    bool serverVerified = true,
  }) {
    final displayName = data['displayName'];
    final role = data['role'];
    return UserProfile(
      displayName: displayName is String ? displayName : null,
      role: UserRoles.canonicalize(role is String ? role : null),
      active: data['active'] == true,
      deleted: data['deleted'] == true,
      serverVerified: serverVerified,
    );
  }
}
