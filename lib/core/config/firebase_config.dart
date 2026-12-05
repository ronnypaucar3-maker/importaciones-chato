import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class FirebaseConfig {
  FirebaseConfig._();

  static const projectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: 'importaciones-chato',
  );
  static const _apiKeyFromEnvironment = String.fromEnvironment(
    'FIREBASE_API_KEY',
  );
  static const _messagingSenderIdFromEnvironment = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );
  static const _webAppIdFromEnvironment = String.fromEnvironment(
    'FIREBASE_WEB_APP_ID',
  );
  static const androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');

  static const _webApiKey = 'AIzaSyB7rP59lFCbH8ELQwRXeHbCj7COaEG3AGs';
  static const _webMessagingSenderId = '78145445675';
  static const _webAppId = '1:78145445675:web:fc078aeb915494f19fef6e';

  static String get apiKey => kIsWeb && _apiKeyFromEnvironment.isEmpty
      ? _webApiKey
      : _apiKeyFromEnvironment;

  static String get messagingSenderId =>
      kIsWeb && _messagingSenderIdFromEnvironment.isEmpty
      ? _webMessagingSenderId
      : _messagingSenderIdFromEnvironment;

  static String get webAppId =>
      _webAppIdFromEnvironment.isEmpty ? _webAppId : _webAppIdFromEnvironment;

  static bool get _hasExplicitOptions {
    final appId = kIsWeb ? webAppId : androidAppId;
    return apiKey.isNotEmpty &&
        messagingSenderId.isNotEmpty &&
        appId.isNotEmpty &&
        projectId.isNotEmpty;
  }

  static bool get usesAndroidNativeOptions =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_hasExplicitOptions;

  static bool get isConfigured {
    return _hasExplicitOptions || usesAndroidNativeOptions;
  }

  static Future<FirebaseApp> initializeApp() {
    if (usesAndroidNativeOptions) {
      return Firebase.initializeApp();
    }
    return Firebase.initializeApp(options: currentPlatformOptions);
  }

  static FirebaseOptions get currentPlatformOptions {
    if (!_hasExplicitOptions) {
      throw StateError('Firebase no está configurado para esta plataforma.');
    }

    return FirebaseOptions(
      apiKey: apiKey,
      appId: kIsWeb ? webAppId : androidAppId,
      messagingSenderId: messagingSenderId,
      projectId: projectId,
      authDomain: kIsWeb ? '$projectId.firebaseapp.com' : null,
    );
  }
}
