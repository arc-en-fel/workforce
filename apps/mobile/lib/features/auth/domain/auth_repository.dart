enum AuthSignal { signedIn, signedOut, recovery, refreshed }

class PasswordVerificationRequired implements Exception {}

abstract class AuthRepository {
  Stream<AuthSignal> get changes;
  bool get hasSession;
  String? get userId;
  String? get email;
  Future<void> validateSession();
  Future<void> signIn(String email, String password);
  Future<void> signOut();
  Future<void> requestPasswordReset(String email);
  Future<void> requestPasswordChangeVerification();
  Future<void> updatePassword(String password, {String? nonce});
}
