import 'package:firebase_auth/firebase_auth.dart';

class PasswordRecoveryController {
  PasswordRecoveryController({FirebaseAuth? firebaseAuth})
    : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance;

  final FirebaseAuth _firebaseAuth;

  Future<void> sendPasswordReset(String email) {
    return _firebaseAuth.sendPasswordResetEmail(email: email);
  }

  static bool shouldShowGenericConfirmation(FirebaseAuthException error) {
    return error.code == 'user-not-found' || error.code == 'user-disabled';
  }

  static String errorMessage(FirebaseAuthException error) {
    return switch (error.code) {
      'invalid-email' => 'El correo no tiene un formato válido.',
      'too-many-requests' =>
        'Hubo varios intentos. Espera un momento antes de volver a intentarlo.',
      'network-request-failed' =>
        'No hay conexión con Firebase. Revisa internet e inténtalo otra vez.',
      'operation-not-allowed' => 'La recuperación por correo no está habilitada en Firebase Authentication.',
      _ => 'No se pudo enviar el enlace. Inténtalo nuevamente.',
    };
  }
}
