import 'package:firebase_core/firebase_core.dart';

import '../../../core/models/user_roles.dart';
import '../models/account_audit_event.dart';
import '../models/managed_account.dart';
import '../services/user_management_service.dart';

class AdminController {
  AdminController({
    required this._userManagement,
    required this.actorUid,
    required this.actorEmail,
    required this.actorRole,
  }) {
    final now = DateTime.now();
    _todayAuditStart = DateTime(now.year, now.month, now.day);
  }

  static const operationalRoles = ['Caja', 'Pasillo'];
  static const deletableRoles = [
    'Caja',
    'Pasillo',
    UserRoles.legacySupplier,
    UserRoles.legacyManager,
    UserRoles.generalManager,
  ];

  final UserManagementOperations _userManagement;
  final String actorUid;
  final String? actorEmail;
  final String actorRole;
  late final DateTime _todayAuditStart;
  late final Stream<List<AccountAuditEvent>> _recentAuditStream =
      _userManagement.watchRecentAuditLogs();
  late final Stream<List<AccountAuditEvent>> _todayAuditStream = _userManagement
      .watchAuditLogsSince(_todayAuditStart);

  Stream<List<ManagedAccount>> get users {
    _requireAdministrator();
    return _userManagement.watchUsers();
  }

  Stream<List<AccountAuditEvent>> get recentAuditLogs {
    _requireAdministrator();
    return _recentAuditStream;
  }

  Stream<List<AccountAuditEvent>> get todayAuditLogs {
    _requireAdministrator();
    return _todayAuditStream;
  }

  bool canManageAccount(ManagedAccount account) {
    final role = account.role;
    return !account.deleted &&
        role != null &&
        [...operationalRoles, UserRoles.legacySupplier].contains(role);
  }

  bool canDeleteAccount(ManagedAccount account) {
    return actorRole == 'Administrador' &&
        account.uid != actorUid &&
        !account.deleted &&
        account.role != null &&
        deletableRoles.contains(account.role);
  }

  Future<void> createOperationalAccount({
    required String name,
    required String email,
    required String password,
    required String role,
  }) {
    _requireAdministrator();
    if (!operationalRoles.contains(role)) {
      throw const AdminControllerException(
        'Solo se pueden crear cuentas de Caja y Pasillo desde este perfil.',
      );
    }
    return _userManagement.createOperationalAccount(
      name: name,
      email: email,
      password: password,
      role: role,
      actorUid: actorUid,
      actorEmail: actorEmail,
    );
  }

  Future<void> setAccountActive({
    required ManagedAccount account,
    required bool active,
  }) {
    _requireAdministrator();
    final role = account.role;
    if (role == null || !canManageAccount(account)) {
      throw const AdminControllerException(
        'Este perfil no puede desactivar cuentas de Gerencia o Administración.',
      );
    }
    return _userManagement.setAccountActive(
      uid: account.uid,
      role: role,
      active: active,
      actorUid: actorUid,
      actorEmail: actorEmail,
    );
  }

  Future<void> softDeleteAccount({required ManagedAccount account}) {
    _requireAdministrator();
    if (account.uid == actorUid) {
      throw const AdminControllerException(
        'No puedes retirar tu propia cuenta desde esta función.',
      );
    }
    if (account.deleted || !deletableRoles.contains(account.role)) {
      throw const AdminControllerException(
        'Solo se pueden retirar del sistema cuentas activas de Caja, Pasillo, Proveedor y Gerente General.',
      );
    }
    return _userManagement.softDeleteAccount(
      uid: account.uid,
      actorUid: actorUid,
      actorEmail: actorEmail,
    );
  }

  void _requireAdministrator() {
    if (actorRole != 'Administrador') {
      throw const AdminControllerException(
        'Esta operación requiere permisos de Administrador.',
      );
    }
  }

  static String firebaseErrorMessage(FirebaseException error) {
    return switch (error.code) {
      'permission-denied' => 'Firebase rechazó la operación. Verifica las reglas y los permisos del perfil.',
      'email-already-in-use' => 'Ese correo ya tiene una cuenta.',
      'invalid-email' => 'El correo ingresado no es válido.',
      'weak-password' => 'La contraseña debe tener al menos 6 caracteres.',
      'network-request-failed' =>
        'No hay conexión con Firebase. Revisa internet e inténtalo otra vez.',
      _ => 'No se completó la operación (${error.code}).',
    };
  }
}

class AdminControllerException implements Exception {
  const AdminControllerException(this.message);

  final String message;
}
