import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Sign-in with Firebase Authentication.
///
/// Google and Apple use Firebase Auth's own providers, so no extra plugins are
/// needed. Enable each provider in Firebase Console → Authentication.
class AuthService {
  AuthService([FirebaseAuth? auth]) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  Stream<User?> authStateChanges() => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  String? _newAccountName;

  /// The name typed on the sign-up form, handed over once to whoever creates
  /// the profile. Firebase signs a new account in *before* updateDisplayName
  /// finishes, so the profile can't rely on `user.displayName` being set yet.
  String? takeNewAccountName() {
    final name = _newAccountName;
    _newAccountName = null;
    return name;
  }

  Future<UserCredential> registerWithEmail(String name, String email, String password) async {
    _newAccountName = name.trim();
    final UserCredential cred;
    try {
      cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
    } catch (_) {
      _newAccountName = null; // no account, so nobody will claim the name
      rethrow;
    }
    // The account exists now; even if this fails, the profile still gets the name.
    await cred.user?.updateDisplayName(name.trim());
    return cred;
  }

  Future<void> sendPasswordReset(String email) => _auth.sendPasswordResetEmail(email: email.trim());

  Future<UserCredential> signInWithGoogle() {
    final provider = GoogleAuthProvider()..addScope('email');
    return kIsWeb ? _auth.signInWithPopup(provider) : _auth.signInWithProvider(provider);
  }

  /// Required by the App Store whenever Google sign-in is offered on iOS.
  Future<UserCredential> signInWithApple() {
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    return kIsWeb ? _auth.signInWithPopup(provider) : _auth.signInWithProvider(provider);
  }

  Future<void> signOut() => _auth.signOut();

  /// Firebase only deletes an account that signed in within the last few
  /// minutes. Check this *before* removing any data, so a refused delete
  /// doesn't leave a signed-in account with no profile.
  Future<void> ensureRecentSignIn() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final authTime = (await user.getIdTokenResult()).authTime;
    if (authTime == null || DateTime.now().difference(authTime) > const Duration(minutes: 5)) {
      throw FirebaseAuthException(code: 'requires-recent-login');
    }
  }

  /// Deletes the Firebase Auth account. Call after removing the user's data.
  /// Firebase may ask the person to sign in again first ('requires-recent-login').
  Future<void> deleteCurrentUser() async {
    await _auth.currentUser?.delete();
  }
}

/// Turns Firebase error codes into short, friendly messages.
String authErrorMessage(Object error) {
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-email':
        return 'That email address doesn’t look right.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email or password is incorrect.';
      case 'email-already-in-use':
        return 'An account with this email already exists. Try signing in.';
      case 'weak-password':
        return 'Use at least 6 characters for your password.';
      case 'requires-recent-login':
        return 'For your security, please sign out, sign in again, then try once more.';
      case 'network-request-failed':
        return 'No internet connection.';
      case 'popup-closed-by-user':
      case 'web-context-canceled':
      case 'canceled':
        return 'Sign-in was cancelled.';
    }
    return error.message ?? 'Sign-in failed (${error.code}).';
  }
  return 'Something went wrong. Please try again.';
}
