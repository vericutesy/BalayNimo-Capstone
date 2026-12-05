import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';

/// A user-presentable error. Repositories throw [Failure]; the presentation
/// layer shows [message].
class Failure implements Exception {
  const Failure(this.message);
  final String message;

  /// Maps any thrown object to a friendly [Failure].
  factory Failure.from(Object error) {
    if (error is Failure) return error;
    if (error is FirebaseAuthException) {
      return Failure(_authMessage(error.code));
    }
    if (error is FirebaseException) {
      if (error.code == 'permission-denied' || error.code == 'unauthorized') {
        return const Failure('You do not have permission to do that.');
      }
      if (error.code == 'unavailable') {
        return const Failure('No connection. Check your internet and retry.');
      }
    }
    return const Failure(AppStrings.genericError);
  }

  static String _authMessage(String code) {
    switch (code) {
      case 'invalid-email':
        return AppStrings.invalidEmail;
      case 'user-disabled':
        return AppStrings.accountSuspended;
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'weak-password':
        return AppStrings.passwordShort;
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      case 'network-request-failed':
        return 'No connection. Check your internet and retry.';
      default:
        return AppStrings.genericError;
    }
  }

  @override
  String toString() => message;
}
