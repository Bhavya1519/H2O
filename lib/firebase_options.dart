// File generated manually from `firebase apps:sdkconfig` for h2o-smart-bottle-studio.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for ios - '
          'register an iOS app in Firebase and add its options here.',
        );
      case TargetPlatform.macOS:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for macos.',
        );
      case TargetPlatform.windows:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for windows.',
        );
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDZcP3tUpF_j9RmZQeg5mhPNOanrtMIhpE',
    appId: '1:709237455616:web:f70c017c9c7bcc16fc11e5',
    messagingSenderId: '709237455616',
    projectId: 'h2o-smart-bottle-studio',
    authDomain: 'h2o-smart-bottle-studio.firebaseapp.com',
    storageBucket: 'h2o-smart-bottle-studio.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBS6JLY6bhFWbpkQFEC6oKOOYkH1SF06p8',
    appId: '1:709237455616:android:b6a62d579adeb920fc11e5',
    messagingSenderId: '709237455616',
    projectId: 'h2o-smart-bottle-studio',
    storageBucket: 'h2o-smart-bottle-studio.firebasestorage.app',
  );
}
