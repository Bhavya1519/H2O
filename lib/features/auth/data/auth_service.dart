import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Result of checking stored session validity at app launch or resume.
enum SessionRestoreStatus {
  signedOut,
  authenticated,
  expired,
}

/// Handles end-to-end Firebase Authentication and 30-day session persistence for H2O.
class AuthService {
  AuthService({
    FirebaseAuth? firebaseAuth,
    Future<SharedPreferences> Function()? prefsProvider,
    DateTime Function()? clock,
  })  : _overrideAuth = firebaseAuth,
        _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
        _clock = clock ?? DateTime.now;

  /// Log out automatically if the app is unused for more than 30 days.
  static const Duration sessionInactivityTimeout = Duration(days: 30);

  static const String _sessionActiveKey = 'h2o_session_active';
  static const String _sessionEmailKey = 'h2o_session_email';
  static const String _sessionNameKey = 'h2o_session_name';
  static const String _lastActiveMsKey = 'h2o_last_active_ms';

  static bool _cachedSessionActive = false;
  static bool _expiredNoticePending = false;
  static String? _cachedEmail;
  static String? _cachedDisplayName;

  final FirebaseAuth? _overrideAuth;
  final Future<SharedPreferences> Function() _prefsProvider;
  final DateTime Function() _clock;

  FirebaseAuth? get _auth {
    if (_overrideAuth != null) return _overrideAuth;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseAuth.instance;
  }

  /// Currently signed-in Firebase user, or `null` when signed out or
  /// before Firebase is initialized.
  User? get currentUser => _auth?.currentUser;

  /// True when an active, non-expired session is currently present.
  bool get hasActiveSession =>
      _cachedSessionActive || (_auth?.currentUser != null && !_expiredNoticePending);

  /// Cached user email for offline/startup display.
  String? get savedEmail => currentUser?.email ?? _cachedEmail;

  /// Cached user display name for offline/startup display.
  String? get savedDisplayName => currentUser?.displayName ?? _cachedDisplayName;

  /// Returns true once if the user was signed out due to >30 days of inactivity.
  static bool consumeExpiredNotice() {
    final flag = _expiredNoticePending;
    _expiredNoticePending = false;
    return flag;
  }

  /// Resets in-memory cached session flags (useful in unit tests).
  static void resetSessionCacheForTest() {
    _cachedSessionActive = false;
    _expiredNoticePending = false;
    _cachedEmail = null;
    _cachedDisplayName = null;
  }

  Future<SharedPreferences?> _safePrefs() async {
    try {
      return await _prefsProvider();
    } catch (_) {
      return null;
    }
  }

  /// Stream of authentication state changes.
  Stream<User?> authStateChanges() =>
      _auth?.authStateChanges() ?? const Stream<User?>.empty();

  /// Restores persisted session state and enforces the 30-day inactivity timeout.
  Future<SessionRestoreStatus> restoreAndValidateSession({
    bool waitForFirebaseRestore = false,
  }) async {
    final auth = _auth;
    if (waitForFirebaseRestore && auth != null && auth.currentUser == null) {
      try {
        await auth.authStateChanges().first.timeout(const Duration(seconds: 2));
      } catch (_) {}
    }

    final prefs = await _safePrefs();
    final firebaseUser = auth?.currentUser;
    final storedActive = prefs?.getBool(_sessionActiveKey) ?? false;
    final lastActiveMs = prefs?.getInt(_lastActiveMsKey);
    _cachedEmail = firebaseUser?.email ?? prefs?.getString(_sessionEmailKey);
    _cachedDisplayName =
        firebaseUser?.displayName ?? prefs?.getString(_sessionNameKey);

    // Preserve users who were already logged in with Firebase before session tracking existed.
    if (firebaseUser != null && !storedActive && lastActiveMs == null) {
      await markSessionActive(
        email: firebaseUser.email,
        displayName: firebaseUser.displayName,
      );
      return SessionRestoreStatus.authenticated;
    }

    if (!storedActive && firebaseUser == null) {
      _cachedSessionActive = false;
      return SessionRestoreStatus.signedOut;
    }

    // If Firebase Auth is initialized and no longer has a user, clear stale flags.
    if (auth != null && firebaseUser == null) {
      await _clearPersistedSession(prefs);
      return SessionRestoreStatus.signedOut;
    }

    if (lastActiveMs != null) {
      final lastActive = DateTime.fromMillisecondsSinceEpoch(lastActiveMs);
      final elapsed = _clock().difference(lastActive);
      if (elapsed > sessionInactivityTimeout) {
        await signOut();
        _expiredNoticePending = true;
        return SessionRestoreStatus.expired;
      }
    }

    await markSessionActive(
      email: _cachedEmail,
      displayName: _cachedDisplayName,
    );
    return SessionRestoreStatus.authenticated;
  }

  /// Marks the user session active and updates the last-activity timestamp.
  Future<void> markSessionActive({String? email, String? displayName}) async {
    _cachedSessionActive = true;
    _expiredNoticePending = false;
    if (email != null && email.trim().isNotEmpty) {
      _cachedEmail = email.trim();
    }
    if (displayName != null && displayName.trim().isNotEmpty) {
      _cachedDisplayName = displayName.trim();
    }
    final prefs = await _safePrefs();
    if (prefs == null) return;
    await prefs.setBool(_sessionActiveKey, true);
    await prefs.setInt(_lastActiveMsKey, _clock().millisecondsSinceEpoch);
    if (_cachedEmail != null) {
      await prefs.setString(_sessionEmailKey, _cachedEmail!);
    }
    if (_cachedDisplayName != null) {
      await prefs.setString(_sessionNameKey, _cachedDisplayName!);
    }
  }

  /// Updates the last-active timestamp when an active session is used.
  Future<void> recordActivity() async {
    if (!hasActiveSession) return;
    final prefs = await _safePrefs();
    if (prefs == null) return;
    await prefs.setInt(_lastActiveMsKey, _clock().millisecondsSinceEpoch);
  }

  Future<void> _clearPersistedSession(SharedPreferences? prefs) async {
    _cachedSessionActive = false;
    _cachedEmail = null;
    _cachedDisplayName = null;
    if (prefs == null) return;
    await prefs.remove(_sessionActiveKey);
    await prefs.remove(_lastActiveMsKey);
    await prefs.remove(_sessionEmailKey);
    await prefs.remove(_sessionNameKey);
  }

  /// Signs an existing user in with email and password.
  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final auth = _requireAuth();
    final credential = await auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await markSessionActive(
      email: credential.user?.email ?? email,
      displayName: credential.user?.displayName,
    );
    return credential;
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
    await markSessionActive(
      email: credential.user?.email ?? email,
      displayName: trimmedName.isNotEmpty
          ? trimmedName
          : credential.user?.displayName,
    );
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

  /// Signs out the current Firebase session and clears persisted session data.
  Future<void> signOut() async {
    final prefs = await _safePrefs();
    await _clearPersistedSession(prefs);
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
