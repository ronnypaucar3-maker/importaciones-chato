import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/config/firebase_config.dart';

void main() {
  test('Android continues to use its native Firebase configuration', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(FirebaseConfig.usesAndroidNativeOptions, isTrue);
    expect(FirebaseConfig.isConfigured, isTrue);
  });
}
