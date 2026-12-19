import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../firebase_options.dart';

/// Google Sign-In via Firebase Auth.
/// [available] is true only when the app was built with a Firebase
/// config (google-services.json) — initialisation is attempted once
/// at startup and any failure simply marks it unavailable, so the
/// app never crashes and the CMS profile keeps working offline.
class GoogleAuthService {
  static bool available = false;

  static Future<void> init() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
      }
      available = true;
    } catch (e) {
      // A duplicate-app error still means Firebase is usable.
      available = Firebase.apps.isNotEmpty;
      debugPrint('Firebase init: $e (available=$available)');
    }
  }

  /// AI features call this first: if startup init failed (or was
  /// skipped), one retry happens here instead of the AI call dying
  /// with an opaque [core/no-app] error hidden behind "AI is busy".
  static Future<bool> ensureInitialized() async {
    if (available && Firebase.apps.isNotEmpty) return true;
    await init();
    return available;
  }

  /// Returns (name, email, photoUrl) on success, null if the user
  /// cancelled, or throws with a readable message on failure.
  static Future<({String name, String email, String? photoUrl})?>
  signIn() async {
    if (!available) {
      throw Exception('Google Sign-In is not configured in this build yet.');
    }
    final googleSignIn = GoogleSignIn.instance;
    await googleSignIn.initialize(
      serverClientId: DefaultFirebaseOptions.googleServerClientId,
    );
    final account = await googleSignIn.authenticate();
    final auth = account.authentication;
    final credential = GoogleAuthProvider.credential(idToken: auth.idToken);
    final result = await FirebaseAuth.instance.signInWithCredential(credential);
    final user = result.user;
    if (user == null) return null;
    return (
      name: user.displayName ?? account.displayName ?? 'Student',
      email: user.email ?? account.email,
      photoUrl: user.photoURL,
    );
  }

  static Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
      await FirebaseAuth.instance.signOut();
    } catch (_) {
      // Not configured / already signed out — nothing to do.
    }
  }
}
