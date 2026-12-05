import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

/// Handles end-to-end Firebase Authentication operations for H2O.
class AuthService {
  AuthService({FirebaseAuth? firebaseAuth}) : _overrideAuth = firebaseAuth;

  final FirebaseAuth? _overrideAuth;

  FirebaseAuth? get _auth {
    if (_overrideAuth != null) return _overrideAuth;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseAuth.instance;
  }

  /// Currently signed-in Firebase user, or `null` when signed out or
  /// before Firebase is initialized.
  User? get currentUser => _auth?.currentUser;

  /// Stream of authentication state changes.
  Stream<User?> authStateChanges() =>
      _auth?.authStateChanges() ?? const Stream<User?>.empty();

  /// Signs an existing user in with email and password.
  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final auth = _requireAuth();
    return auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Registers a new account with email/password and stores [fullName].
  Future<UserCredential> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final auth = _requireAuth();
    final credential = await auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final trimmedName = fullName.trim();
    if (trimmedName.isNotEmpty && credential.user != null) {
      await credential.user!.updateDisplayName(trimmedName);
      await credential.user!.reload();
    }
    return credential;
  }

  /// Sends a Firebase password reset email to [email].
  Future<void> sendPasswordResetEmail({required String email}) async {
    final auth = _requireAuth();
    await auth.sendPasswordResetEmail(
      email: email.trim(),
      actionCodeSettings: ActionCodeSettings(
        url: 'https://h2o-smart-bottle-studio.web.app/login',
        handleCodeInApp: false,
      ),
    );
  }

  /// Signs out the current Firebase session.
  Future<void> signOut() async {
    final auth = _auth;
    if (auth == null) return;
    await auth.signOut();
  }

  FirebaseAuth _requireAuth() {
    final auth = _auth;
    if (auth == null) {
      throw FirebaseAuthException(
        code: 'firebase-not-initialized',
        message: 'Firebase has not been initialized for this platform.',
      );
    }
    return auth;
  }

  /// Maps Firebase Auth exceptions into user-friendly error messages.
  static String friendlyErrorMessage(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-email':
          return 'Please enter a valid email address.';
        case 'user-disabled':
          return 'This account has been disabled.';
        case 'user-not-found':
          return 'No account found with this email.';
        case 'wrong-password':
        case 'invalid-credential':
          return 'Incorrect email or password.';
        case 'email-already-in-use':
          return 'An account already exists for this email.';
        case 'weak-password':
          return 'Password is too weak. Use at least 6 characters.';
        case 'operation-not-allowed':
          return 'Email/password sign-in is not enabled on Firebase.';
        case 'too-many-requests':
          return 'Too many attempts. Please try again in a moment.';
        case 'network-request-failed':
          return 'Network error. Check your internet connection.';
        case 'firebase-not-initialized':
          return 'Firebase is not configured for this platform.';
        default:
          return error.message ?? 'Authentication failed. Please try again.';
      }
    }
    return 'Something went wrong. Please try again.';
  }
}
