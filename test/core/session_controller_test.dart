import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/controllers/session_controller.dart';
import 'package:flutter_application_1/core/models/user_profile.dart';

void main() {
  test('legacy manager profile normalizes to General Manager', () {
    final profile = UserProfile.fromMap({
      'displayName': 'Gerente',
      'role': 'Gerente',
      'active': true,
    });

    expect(profile.role, 'Gerente General');
  });

  test('application access stays limited to active authorized profiles', () {
    for (final role in [
      'Administrador',
      'Gerente General',
      'Gerente',
      'Caja',
      'Pasillo',
    ]) {
      expect(
        SessionController.canAccessApplication(
          UserProfile(displayName: 'Usuario', role: role, active: true),
        ),
        isTrue,
      );
    }

    expect(
      SessionController.canAccessApplication(
        const UserProfile(displayName: 'Usuario', role: 'Caja', active: false),
      ),
      isFalse,
    );
    expect(
      SessionController.canAccessApplication(
        const UserProfile(
          displayName: 'Usuario',
          role: 'Proveedor',
          active: true,
        ),
      ),
      isFalse,
    );
    expect(
      SessionController.canAccessApplication(
        const UserProfile(
          displayName: 'Usuario',
          role: 'Caja',
          active: true,
          deleted: true,
        ),
      ),
      isFalse,
    );
    expect(
      SessionController.canAccessApplication(
        const UserProfile(
          displayName: 'Usuario',
          role: 'Caja',
          active: true,
          serverVerified: false,
        ),
      ),
      isFalse,
    );
    expect(
      SessionController.canAccessApplication(
        const UserProfile(
          displayName: 'Usuario',
          role: 'Desconocido',
          active: true,
        ),
      ),
      isFalse,
    );
    expect(SessionController.canAccessApplication(null), isFalse);
  });
}
