import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/account_audit_event.dart';
import '../models/managed_account.dart';

abstract interface class UserManagementOperations {
  Stream<List<ManagedAccount>> watchUsers();

  Stream<List<AccountAuditEvent>> watchRecentAuditLogs();

  Stream<List<AccountAuditEvent>> watchAuditLogsSince(DateTime start);

  Future<void> createOperationalAccount({
    required String name,
    required String email,
    required String password,
    required String role,
    required String actorUid,
    required String? actorEmail,
  });

  Future<void> setAccountActive({
    required String uid,
    required String role,
    required bool active,
    required String actorUid,
    required String? actorEmail,
  });

  Future<void> softDeleteAccount({
    required String uid,
    required String actorUid,
    required String? actorEmail,
  });
}

class UserManagementService implements UserManagementOperations {
  UserManagementService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  CollectionReference<Map<String, dynamic>> get _auditLogs =>
      _firestore.collection('auditLogs');

  @override
  Stream<List<ManagedAccount>> watchUsers() {
    return _users.snapshots().map(_accountsFrom);
  }

  List<ManagedAccount> _accountsFrom(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    return snapshot.docs
        .map(ManagedAccount.fromSnapshot)
        .where((account) => !account.deleted)
        .toList();
  }

  @override
  Stream<List<AccountAuditEvent>> watchRecentAuditLogs() {
    return _auditLogs
        .orderBy('occurredAt', descending: true)
        .limit(10)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(AccountAuditEvent.fromSnapshot).toList(),
        );
  }

  @override
  Stream<List<AccountAuditEvent>> watchAuditLogsSince(DateTime start) {
    return _auditLogs
        .where('occurredAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(AccountAuditEvent.fromSnapshot).toList(),
        );
  }

  @override
  Future<void> createOperationalAccount({
    required String name,
    required String email,
    required String password,
    required String role,
    required String actorUid,
    required String? actorEmail,
  }) async {
    FirebaseApp? secondaryApp;
    User? createdUser;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: 'account-${DateTime.now().microsecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      createdUser = credential.user;
      if (createdUser == null) {
        throw StateError('Firebase no devolvió la cuenta recién creada.');
      }

      final userRef = _users.doc(createdUser.uid);
      final auditRef = _auditLogs.doc();
      final batch = _firestore.batch();
      batch.set(userRef, {
        'displayName': name,
        'email': email,
        'role': role,
        'active': true,
        'createdBy': actorUid,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(auditRef, {
        'actorUid': actorUid,
        'actorEmail': actorEmail,
        'action': 'user_created',
        'targetUid': createdUser.uid,
        'targetRole': role,
        'occurredAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } on FirebaseException catch (error) {
      if (createdUser != null) {
        try {
          await createdUser.delete();
        } on FirebaseException catch (rollbackError) {
          throw StateError(
            'No se guardó el perfil (${error.code}) y tampoco se pudo retirar la cuenta incompleta (${rollbackError.code}).',
          );
        }
      }
      rethrow;
    } finally {
      if (secondaryApp != null) await secondaryApp.delete();
    }
  }

  @override
  Future<void> setAccountActive({
    required String uid,
    required String role,
    required bool active,
    required String actorUid,
    required String? actorEmail,
  }) async {
    final batch = _firestore.batch();
    batch.update(_users.doc(uid), {
      'active': active,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_auditLogs.doc(), {
      'actorUid': actorUid,
      'actorEmail': actorEmail,
      'action': active ? 'user_activated' : 'user_deactivated',
      'targetUid': uid,
      'targetRole': role,
      'occurredAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  @override
  Future<void> softDeleteAccount({
    required String uid,
    required String actorUid,
    required String? actorEmail,
  }) async {
    if (uid == actorUid) {
      throw StateError('No puedes retirar tu propia cuenta del sistema.');
    }

    final actorRef = _users.doc(actorUid);
    final targetRef = _users.doc(uid);
    final auditRef = _auditLogs.doc(uid);

    await _firestore.runTransaction((transaction) async {
      final actorSnapshot = await transaction.get(actorRef);
      final targetSnapshot = await transaction.get(targetRef);
      final auditSnapshot = await transaction.get(auditRef);

      final actor = actorSnapshot.data();
      if (!actorSnapshot.exists ||
          actor?['active'] != true ||
          actor?['deleted'] == true ||
          actor?['role'] != 'Administrador') {
        throw StateError('Se requiere una cuenta Administrador activa.');
      }
      if (!targetSnapshot.exists) {
        throw StateError('La cuenta seleccionada ya no existe.');
      }
      if (auditSnapshot.exists) {
        throw StateError('La eliminación lógica ya fue registrada.');
      }

      final target = targetSnapshot.data()!;
      final role = target['role'];
      if (target['deleted'] == true ||
          ![
            'Caja',
            'Pasillo',
            'Proveedor',
            'Gerente',
            'Gerente General',
          ].contains(role)) {
        throw StateError(
          'Solo se pueden retirar del sistema cuentas de Caja, Pasillo, Proveedor y Gerente General.',
        );
      }

      transaction.update(targetRef, {
        'active': false,
        'deleted': true,
        'deletedAt': FieldValue.serverTimestamp(),
        'deletedBy': actorUid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(auditRef, {
        'actorUid': actorUid,
        'actorEmail': actorEmail,
        'action': 'user_deleted',
        'targetUid': uid,
        'targetRole': role,
        'occurredAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
