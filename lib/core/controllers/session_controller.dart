import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_profile.dart';
import '../models/user_roles.dart';
import '../services/user_profile_service.dart';
import 'auth_controller.dart';

class SessionController {
  SessionController({
    AuthController? authController,
    UserProfileOperations? userProfiles,
  }) : _authController = authController ?? AuthController(),
       _userProfiles = userProfiles ?? UserProfileService();

  final AuthController _authController;
  final UserProfileOperations _userProfiles;

  AuthController get authController => _authController;

  Stream<User?> authStateChanges() => _authController.authStateChanges();

  Stream<UserProfile?> watchProfile(String uid) =>
      _userProfiles.watchProfile(uid);

  Future<void> signOut() => _authController.signOut();

  static bool canAccessApplication(UserProfile? profile) {
    return profile != null &&
        profile.serverVerified &&
        profile.active &&
        !profile.deleted &&
        UserRoles.isAuthorized(profile.role);
  }
}
