import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/controllers/auth_controller.dart';
import 'package:flutter_application_1/core/controllers/password_recovery_controller.dart';

void main() {
  group('AuthController', () {
    test('keeps sign-in errors understandable and non-specific', () {
      expect(
        AuthController.signInErrorMessage(
          FirebaseAuthException(code: 'invalid-credential'),
        ),
        'El correo o la contraseña no son correctos.',
      );
      expect(
        AuthController.signInErrorMessage(
          FirebaseAuthException(code: 'user-disabled'),
        ),
        'Esta cuenta está desactivada. Contacta al Administrador.',
      );
    });
  });

  group('PasswordRecoveryController', () {
    test('uses the same confirmation for unknown and disabled accounts', () {
      expect(
        PasswordRecoveryController.shouldShowGenericConfirmation(
          FirebaseAuthException(code: 'user-not-found'),
        ),
        isTrue,
      );
      expect(
        PasswordRecoveryController.shouldShowGenericConfirmation(
          FirebaseAuthException(code: 'user-disabled'),
        ),
        isTrue,
      );
      expect(
        PasswordRecoveryController.shouldShowGenericConfirmation(
          FirebaseAuthException(code: 'network-request-failed'),
        ),
        isFalse,
      );
    });

    test('maps recoverable Firebase errors for the existing UI', () {
      expect(
        PasswordRecoveryController.errorMessage(
          FirebaseAuthException(code: 'network-request-failed'),
        ),
        'No hay conexión con Firebase. Revisa internet e inténtalo otra vez.',
      );
    });
  });
}
