import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this.client, {required this.redirectUrl});
  final SupabaseClient client;
  final String redirectUrl;
  @override
  bool get hasSession => client.auth.currentSession != null;
  @override
  String? get userId => client.auth.currentUser?.id;
  @override
  String? get email => client.auth.currentUser?.email;
  @override
  Stream<AuthSignal> get changes => client.auth.onAuthStateChange.map((state) {
    if (state.event == AuthChangeEvent.passwordRecovery) {
      return AuthSignal.recovery;
    }
    if (state.event == AuthChangeEvent.signedOut) return AuthSignal.signedOut;
    if (state.event == AuthChangeEvent.tokenRefreshed ||
        state.event == AuthChangeEvent.userUpdated) {
      return AuthSignal.refreshed;
    }
    return AuthSignal.signedIn;
  });
  @override
  Future<void> validateSession() async {
    if (client.auth.currentSession?.isExpired == true) {
      await client.auth.refreshSession();
    }
    await client.auth.getUser();
  }

  @override
  Future<void> signIn(String email, String password) async {
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  @override
  Future<void> signOut() async {
    await client.auth.signOut(scope: SignOutScope.local);
  }

  @override
  Future<void> requestPasswordReset(String email) =>
      client.auth.resetPasswordForEmail(email.trim(), redirectTo: redirectUrl);
  @override
  Future<void> requestPasswordChangeVerification() =>
      client.auth.reauthenticate();
  @override
  Future<void> updatePassword(String password, {String? nonce}) async {
    try {
      await client.auth.updateUser(
        UserAttributes(password: password, nonce: nonce),
      );
    } on AuthException catch (error) {
      if (error.code == 'reauthentication_needed') {
        throw PasswordVerificationRequired();
      }
      rethrow;
    }
  }
}
