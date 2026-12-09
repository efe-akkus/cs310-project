// Public Firebase client identifiers for the Group 31 project. No admin secrets.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Web is not configured. Use Android or iOS.');
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => ios,
      _ => throw UnsupportedError('Run SplitMate on Android or iOS.'),
    };
  }

  static const android = FirebaseOptions(
    apiKey: "AIzaSyBD_2eDReqCYCwalefM1Jporkwi3Z9HhFw",
    appId: "1:105537786099:android:fa21172598d725be69e786",
    messagingSenderId: "105537786099",
    projectId: "splitmate-cs310-group31",
    storageBucket: "splitmate-cs310-group31.firebasestorage.app",
  );
  static const ios = FirebaseOptions(
    apiKey: "AIzaSyBt-_hiBCKRgEWBAFLMV1aC0IHLdahLmic",
    appId: "1:105537786099:ios:9ebfcec54c6619aa69e786",
    messagingSenderId: "105537786099",
    projectId: "splitmate-cs310-group31",
    storageBucket: "splitmate-cs310-group31.firebasestorage.app",
    iosBundleId: "com.example.cs310Project",
  );
}
