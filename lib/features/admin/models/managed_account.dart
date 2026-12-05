import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/models/user_roles.dart';

class ManagedAccount {
  const ManagedAccount({
    required this.uid,
    required this.displayName,
    required this.email,
    required this.role,
    required this.active,
    this.deleted = false,
  });

  final String uid;
  final String? displayName;
  final String? email;
  final String? role;
  final bool active;
  final bool deleted;

  factory ManagedAccount.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();
    return ManagedAccount(
      uid: snapshot.id,
      displayName: data['displayName'] as String?,
      email: data['email'] as String?,
      role: UserRoles.canonicalize(data['role'] as String?),
      active: data['active'] == true,
      deleted: data['deleted'] == true,
    );
  }
}
