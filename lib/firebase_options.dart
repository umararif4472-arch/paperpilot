import 'package:firebase_core/firebase_core.dart';

/// Firebase options for project paperpilot-22c1e, generated
/// from android/app/google-services.json (added 2026-12-14).
/// Explicit options are used instead of the google-services
/// Gradle plugin, whose compatibility with AGP 9 is unproven.
class DefaultFirebaseOptions {
  /// Web OAuth client ID (oauth_client client_type 3). Android
  /// Google Sign-In requires this as serverClientId, otherwise
  /// it throws clientConfigurationError (seen on Umar's phone
  /// 2026-12-15).
  static const String googleServerClientId =
      '500483125758-22bp36fjno03khpdl6963i98m3ltsddr.apps.googleusercontent.com';

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyASnS8CZ1jh6Vwd9OdLrekKl4_9QdBhXSk',
    appId: '1:500483125758:android:0a4ce30e1bcc75c37e10af',
    messagingSenderId: '500483125758',
    projectId: 'paperpilot-22c1e',
    storageBucket: 'paperpilot-22c1e.firebasestorage.app',
  );
}
