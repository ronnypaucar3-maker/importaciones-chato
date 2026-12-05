import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/user_profile.dart';

abstract interface class UserProfileOperations {
  Stream<UserProfile?> watchProfile(String uid);
}

class UserProfileService implements UserProfileOperations {
  UserProfileService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Stream<UserProfile?> watchProfile(String uid) {
    return _firestore
        .collection('users')
        .doc(uid)
        .snapshots(includeMetadataChanges: true)
        .map((snapshot) {
          final data = snapshot.data();
          return snapshot.exists && data != null
              ? UserProfile.fromMap(
                  data,
                  serverVerified: !snapshot.metadata.isFromCache,
                )
              : null;
        });
  }
}
