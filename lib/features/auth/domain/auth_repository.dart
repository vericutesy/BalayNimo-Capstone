import 'package:balaynimo/shared/domain/app_user.dart';

abstract class AuthRepository {
  Future<void> signIn({required String email, required String password});

  /// Creates the Firebase Auth account and the `users/{uid}` profile.
  /// Only [UserRole.tenant] and [UserRole.landlord] may self-register.
  Future<void> register({
    required String email,
    required String password,
    required String displayName,
    required String phoneNumber,
    required UserRole role,
  });

  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
}
