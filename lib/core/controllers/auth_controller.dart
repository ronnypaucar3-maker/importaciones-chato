import 'package:firebase_auth/firebase_auth.dart';

class AuthController {
  AuthController({FirebaseAuth? firebaseAuth})
    : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance;

  final FirebaseAuth _firebaseAuth;

  Stream<User?> authStateChanges() => _firebaseAuth.authStateChanges();

  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) {
    return _firebaseAuth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> signOut() => _firebaseAuth.signOut();

  static String signInErrorMessage(FirebaseAuthException error) {
    return switch (error.code) {
      'invalid-email' => 'El correo no tiene un formato válido.',
      'invalid-credential' ||
      'user-not-found' ||
      'wrong-password' => 'El correo o la contraseña no son correctos.',
      'user-disabled' =>
        'Esta cuenta está desactivada. Contacta al Administrador.',
      'too-many-requests' =>
        'Hubo demasiados intentos. Espera un momento e inténtalo otra vez.',
      'network-request-failed' =>
        'No hay conexión con Firebase. Revisa tu conexión a internet.',
      'operation-not-allowed' =>
        'Firebase Authentication aún no tiene habilitado correo y contraseña.',
      _ => 'No se pudo iniciar sesión (${error.code}). Inténtalo otra vez.',
    };
  }
}
