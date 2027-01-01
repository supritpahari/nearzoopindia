import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Error surfaced to the sign-in UI, already mapped from Firebase codes.
class PhoneAuthException implements Exception {
  const PhoneAuthException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

typedef PhoneCodeSent = void Function(String verificationId, int? resendToken);
typedef PhoneSignedIn = void Function(String phoneNumber);
typedef PhoneNewAccount = void Function(String phoneNumber, String uid);
typedef PhoneFailed = void Function(PhoneAuthException error);

/// Phone (OTP) authentication behind an interface so widget tests can
/// inject a fake instead of a real Firebase app.
abstract class PhoneAuthService {
  Future<void> requestCode({
    required String phoneNumber,
    required PhoneCodeSent onCodeSent,
    required PhoneSignedIn onAutoSignedIn,
    required PhoneFailed onFailed,
    PhoneNewAccount? onNewAccount,
    int? forceResendingToken,
  });

  /// Verifies the typed smsCode and signs in. When the current user is
  /// anonymous (guest identity), the phone credential is linked so saved
  /// offers keep their uid. Returns uid. Throws PhoneAuthException.
  Future<String> confirmCode(String verificationId, String smsCode);

  /// True when the most recent sign-in created a brand-new account.
  bool get lastSignInWasNewUser;

  String? get currentPhone;
  bool get isSignedIn;
  Future<void> signOut();
}

/// FirebasePhoneAuthService backed by Firebase Authentication.
class FirebasePhoneAuthService implements PhoneAuthService {
  FirebasePhoneAuthService([FirebaseAuth? auth])
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  bool _lastSignInWasNewUser = false;

  @override
  bool get lastSignInWasNewUser => _lastSignInWasNewUser;

  static String friendlyMessage(String code) {
    switch (code) {
      case 'invalid-phone-number':
        return 'That phone number does not look right. Check it and try again.';
      case 'invalid-verification-code':
        return 'That code is not right. Check the SMS and try again.';
      case 'code-expired':
      case 'session-expired':
        return 'That code has expired. Resend a new one.';
      case 'too-many-requests':
        return 'Too many attempts. Wait a moment, then resend the code.';
      case 'quota-exceeded':
        return 'SMS sign-in is busy right now. Please try again shortly.';
      case 'network-request-failed':
        return 'No connection. Check your network and try again.';
      case 'operation-not-allowed':
        return 'Phone sign-in is not enabled for this app yet.';
      case 'invalid-app-credential':
      case 'missing-app-credential':
      case 'app-credential-timeout':
        // Web: Firebase rejected this origin/app (unauthorized domain,
        // API-key referrer restriction, or reCAPTCHA config) before it
        // would even send the SMS. On native this is the Play
        // Integrity / app-verification check failing.
        return 'Sign-in security check failed for this app. '
            'On web, open the app on localhost (not 0.0.0.0 or a LAN IP) '
            'and allow this domain in Firebase Authentication settings.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'credential-already-in-use':
        return 'That number is already linked to another account.';
      default:
        return 'Could not sign you in. Please try again.';
    }
  }

  PhoneAuthException _map(FirebaseAuthException e) =>
      PhoneAuthException(e.code, friendlyMessage(e.code));

  @override
  Future<void> requestCode({
    required String phoneNumber,
    required PhoneCodeSent onCodeSent,
    required PhoneSignedIn onAutoSignedIn,
    required PhoneFailed onFailed,
    PhoneNewAccount? onNewAccount,
    int? forceResendingToken,
  }) async {
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        forceResendingToken: forceResendingToken,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (PhoneAuthCredential credential) async {
          try {
            final UserCredential result = await _applyCredential(credential);
            onNewAccount?.call(
              result.user?.phoneNumber ?? phoneNumber,
              result.user?.uid ?? '',
            );
            onAutoSignedIn(result.user?.phoneNumber ?? phoneNumber);
          } on FirebaseAuthException catch (e) {
            onFailed(_map(e));
          } catch (_) {
            onFailed(
              const PhoneAuthException(
                'unknown',
                'Could not sign you in. Please try again.',
              ),
            );
          }
        },
        verificationFailed: (FirebaseAuthException e) => onFailed(_map(e)),
        codeSent: onCodeSent,
        codeAutoRetrievalTimeout: (String _) {},
      );
    } on FirebaseAuthException catch (e) {
      onFailed(_map(e));
    }
  }

  @override
  Future<String> confirmCode(String verificationId, String smsCode) async {
    try {
      final PhoneAuthCredential credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode,
      );
      final UserCredential result = await _applyCredential(credential);
      final String uid = result.user?.uid ?? '';
      if (uid.isEmpty) {
        throw const PhoneAuthException(
          'unknown',
          'Could not sign you in. Please try again.',
        );
      }
      return uid;
    } on FirebaseAuthException catch (e) {
      throw _map(e);
    }
  }

  Future<UserCredential> _applyCredential(
    PhoneAuthCredential credential,
  ) async {
    final User? current = _auth.currentUser;
    UserCredential result;
    if (current != null && current.isAnonymous) {
      try {
        result = await current.linkWithCredential(credential);
      } on FirebaseAuthException catch (e) {
        if (e.code == 'credential-already-in-use') {
          result = await _auth.signInWithCredential(credential);
        } else {
          rethrow;
        }
      }
    } else {
      result = await _auth.signInWithCredential(credential);
    }
    // Brand-new accounts get the customer role flag immediately;
    // anonymous→phone links are covered by
    // NearZoopDataService.ensureUserType() on sign-in.
    _lastSignInWasNewUser = result.additionalUserInfo?.isNewUser == true;
    if (_lastSignInWasNewUser) {
      unawaited(_stampNewUser(result.user?.uid));
    }
    return result;
  }

  /// Stamps `userType: 'user'` on the fresh `users/{uid}` doc
  /// (merge — never clobbers profile fields). Best-effort.
  Future<void> _stampNewUser(String? uid) async {
    if (uid == null || uid.isEmpty) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).set(
        <String, dynamic>{'userType': 'user'},
        SetOptions(merge: true),
      );
    } catch (_) {}
  }

  @override
  String? get currentPhone => _auth.currentUser?.phoneNumber;

  @override
  bool get isSignedIn {
    final User? u = _auth.currentUser;
    return u != null && !u.isAnonymous;
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (_) {}
  }
}
