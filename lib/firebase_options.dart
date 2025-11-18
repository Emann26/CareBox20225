// File generated and fixed for Flutter Web + Android + iOS
// ignore_for_file: type=lint

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
///
/// Example:
/// ```dart
/// import 'firebase_options.dart';
/// // ...
/// await Firebase.initializeApp(
///   options: DefaultFirebaseOptions.currentPlatform,
/// );
/// ```
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for this platform.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCaT4sRjVhMhmBNmRexgIBUu4EF-toOUKQ',
    appId: '1:398238886315:web:3195c85d5369c83fbb4aee',
    messagingSenderId: '398238886315',
    projectId: 'careboxfinal',
    authDomain: 'careboxfinal.firebaseapp.com',
    storageBucket: 'careboxfinal.firebasestorage.app',
    measurementId: 'G-20VQPY72NR',
  );

  // ✅ Web configuration (for your project: careboxfinal)

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD32MpxUTGLDBboo4BLsNLI-3NDavDotwo',
    appId: '1:398238886315:android:aa41966ed5de0538bb4aee',
    messagingSenderId: '398238886315',
    projectId: 'careboxfinal',
    storageBucket: 'careboxfinal.firebasestorage.app',
  );

  // ✅ Android configuration (for your earlier Firebase project)

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCUiv0CkOj9TeMhZplG881fLs-R-uU1xv8',
    appId: '1:398238886315:ios:962f6ea5fdb19300bb4aee',
    messagingSenderId: '398238886315',
    projectId: 'careboxfinal',
    storageBucket: 'careboxfinal.firebasestorage.app',
    iosBundleId: 'com.example.careboxApp',
  );

  // ✅ iOS configuration (for your earlier Firebase project)
}