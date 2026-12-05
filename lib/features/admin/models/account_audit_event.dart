import 'package:cloud_firestore/cloud_firestore.dart';

class AccountAuditEvent {
  const AccountAuditEvent({
    required this.id,
    required this.actorUid,
    required this.actorEmail,
    required this.action,
    required this.targetUid,
    required this.targetRole,
    required this.occurredAt,
    this.targetEmail,
  });

  final String id;
  final String? actorUid;
  final String? actorEmail;
  final String action;
  final String? targetUid;
  final String? targetRole;
  final String? targetEmail;
  final DateTime? occurredAt;

  factory AccountAuditEvent.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();
    final timestamp = data['occurredAt'];
    return AccountAuditEvent(
      id: snapshot.id,
      actorUid: data['actorUid'] as String?,
      actorEmail: data['actorEmail'] as String?,
      action: data['action'] as String? ?? '',
      targetUid: data['targetUid'] as String?,
      targetRole: data['targetRole'] as String?,
      targetEmail: data['targetEmail'] as String?,
      occurredAt: timestamp is Timestamp ? timestamp.toDate() : null,
    );
  }
}
