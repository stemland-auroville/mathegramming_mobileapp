// Firebase settings of the "mathegramming" project, for each platform.
// These keys identify the app to Firebase; they are not secrets.
// Made from `firebase apps:sdkconfig`, in the shape `flutterfire configure` writes.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => ios,
      _ => throw UnsupportedError('Firebase is set up for Android, iOS and the web only.'),
    };
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDCfBMgVjUWhGjzQPxsXekpgJxd0qc__wo',
    appId: '1:522083355688:web:abed749738f2359fb3f91d',
    messagingSenderId: '522083355688',
    projectId: 'mathegramming',
    authDomain: 'mathegramming.firebaseapp.com',
    storageBucket: 'mathegramming.firebasestorage.app',
    measurementId: 'G-QWSP89TQE1',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBnYOBlqTgoAiZYYp5qhCNoOxXhPtd2geM',
    appId: '1:522083355688:android:d40ace721963fc01b3f91d',
    messagingSenderId: '522083355688',
    projectId: 'mathegramming',
    storageBucket: 'mathegramming.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyA9UHh-55vv5-IR1YBYOy0fWsEuZuRExss',
    appId: '1:522083355688:ios:30fe823e0b8b9d39b3f91d',
    messagingSenderId: '522083355688',
    projectId: 'mathegramming',
    storageBucket: 'mathegramming.firebasestorage.app',
    iosBundleId: 'org.stemland.mathegramming',
  );
}
