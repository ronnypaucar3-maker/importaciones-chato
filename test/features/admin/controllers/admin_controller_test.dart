import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/admin/controllers/admin_controller.dart';
import 'package:flutter_application_1/features/admin/models/account_audit_event.dart';
import 'package:flutter_application_1/features/admin/models/managed_account.dart';
import 'package:flutter_application_1/features/admin/services/user_management_service.dart';

void main() {
  group('AdminController', () {
    test('blocks account access and mutations for non-administrators', () {
      final service = _FakeUserManagementOperations();
      final controller = _controller(service, actorRole: 'Gerente');

      expect(() => controller.users, throwsA(isA<AdminControllerException>()));
      expect(
        () => controller.createOperationalAccount(
          name: 'Cajero',
          email: 'caja@example.com',
          password: 'secure-password',
          role: 'Caja',
        ),
        throwsA(isA<AdminControllerException>()),
      );
      expect(
        () => controller.setAccountActive(
          account: _account(role: 'Caja'),
          active: false,
        ),
        throwsA(isA<AdminControllerException>()),
      );
      expect(
        () => controller.softDeleteAccount(account: _account(role: 'Caja')),
        throwsA(isA<AdminControllerException>()),
      );
      expect(controller.canDeleteAccount(_account(role: 'Caja')), isFalse);
      expect(service.createCalls, 0);
      expect(service.activationCalls, 0);
      expect(service.deletionCalls, 0);
    });

    test('provides a fresh user stream for each view', () {
      final service = _FakeUserManagementOperations();
      final controller = _controller(service);

      final firstStream = controller.users;
      final secondStream = controller.users;

      expect(identical(firstStream, secondStream), isFalse);
      expect(service.userWatchCalls, 2);
    });

    test(
      'only manages operational roles and preserves audit actor data',
      () async {
        final service = _FakeUserManagementOperations();
        final controller = _controller(service);
        final account = _account(role: 'Pasillo');

        expect(controller.canManageAccount(account), isTrue);
        expect(controller.canManageAccount(_account(role: 'Gerente')), isFalse);
        expect(
          controller.canManageAccount(_account(role: 'Proveedor')),
          isTrue,
        );

        await controller.setAccountActive(account: account, active: false);

        expect(service.activationCalls, 1);
        expect(service.lastUid, account.uid);
        expect(service.lastRole, 'Pasillo');
        expect(service.lastActive, isFalse);
      },
    );

    test('rejects non-operational roles when creating accounts', () {
      final service = _FakeUserManagementOperations();
      final controller = _controller(service);

      expect(
        () => controller.createOperationalAccount(
          name: 'Gerente',
          email: 'gerente@example.com',
          password: 'secure-password',
          role: 'Gerente',
        ),
        throwsA(isA<AdminControllerException>()),
      );
      expect(service.createCalls, 0);
    });

    test('does not create accounts with the retired supplier role', () {
      final service = _FakeUserManagementOperations();
      final controller = _controller(service);

      expect(
        () => controller.createOperationalAccount(
          name: 'Proveedor',
          email: 'proveedor@example.com',
          password: 'secure-password',
          role: 'Proveedor',
        ),
        throwsA(isA<AdminControllerException>()),
      );
      expect(service.createCalls, 0);
    });

    test('deletes allowed accounts other than the actor', () async {
      final service = _FakeUserManagementOperations();
      final controller = _controller(service);
      final account = _account(role: 'Gerente');

      for (final role in [
        'Caja',
        'Pasillo',
        'Proveedor',
        'Gerente',
        'Gerente General',
      ]) {
        expect(controller.canDeleteAccount(_account(role: role)), isTrue);
      }
      expect(controller.canDeleteAccount(account), isTrue);
      expect(controller.canManageAccount(account), isFalse);
      expect(
        controller.canDeleteAccount(_account(role: 'Administrador')),
        isFalse,
      );
      expect(
        controller.canDeleteAccount(_account(role: 'Caja', uid: 'admin-uid')),
        isFalse,
      );
      expect(
        controller.canDeleteAccount(_account(role: 'Caja', deleted: true)),
        isFalse,
      );

      await controller.softDeleteAccount(account: account);

      expect(service.deletionCalls, 1);
      expect(service.lastUid, account.uid);
      expect(service.lastActorUid, 'admin-uid');
      expect(service.lastActorEmail, 'admin@example.com');
    });

    test('rejects deletion of administrators and self', () {
      final service = _FakeUserManagementOperations();
      final controller = _controller(service);

      expect(
        () => controller.softDeleteAccount(
          account: _account(role: 'Administrador'),
        ),
        throwsA(isA<AdminControllerException>()),
      );
      expect(
        () => controller.softDeleteAccount(
          account: _account(role: 'Caja', uid: 'admin-uid'),
        ),
        throwsA(isA<AdminControllerException>()),
      );
      expect(service.deletionCalls, 0);
    });
  });
}

AdminController _controller(
  UserManagementOperations service, {
  String actorRole = 'Administrador',
}) {
  return AdminController(
    userManagement: service,
    actorUid: 'admin-uid',
    actorEmail: 'admin@example.com',
    actorRole: actorRole,
  );
}

ManagedAccount _account({
  required String role,
  String uid = 'account-uid',
  bool deleted = false,
}) {
  return ManagedAccount(
    uid: uid,
    displayName: 'Cuenta',
    email: 'account@example.com',
    role: role,
    active: true,
    deleted: deleted,
  );
}

class _FakeUserManagementOperations implements UserManagementOperations {
  int userWatchCalls = 0;
  int createCalls = 0;
  int activationCalls = 0;
  int deletionCalls = 0;
  String? lastUid;
  String? lastRole;
  bool? lastActive;
  String? lastActorUid;
  String? lastActorEmail;

  @override
  Future<void> createOperationalAccount({
    required String name,
    required String email,
    required String password,
    required String role,
    required String actorUid,
    required String? actorEmail,
  }) async {
    createCalls++;
  }

  @override
  Future<void> setAccountActive({
    required String uid,
    required String role,
    required bool active,
    required String actorUid,
    required String? actorEmail,
  }) async {
    activationCalls++;
    lastUid = uid;
    lastRole = role;
    lastActive = active;
    lastActorUid = actorUid;
    lastActorEmail = actorEmail;
  }

  @override
  Future<void> softDeleteAccount({
    required String uid,
    required String actorUid,
    required String? actorEmail,
  }) async {
    deletionCalls++;
    lastUid = uid;
    lastActorUid = actorUid;
    lastActorEmail = actorEmail;
  }

  @override
  Stream<List<AccountAuditEvent>> watchAuditLogsSince(DateTime start) =>
      const Stream.empty();

  @override
  Stream<List<AccountAuditEvent>> watchRecentAuditLogs() =>
      const Stream.empty();

  @override
  Stream<List<ManagedAccount>> watchUsers() {
    userWatchCalls++;
    return Stream.value(const <ManagedAccount>[]);
  }
}
