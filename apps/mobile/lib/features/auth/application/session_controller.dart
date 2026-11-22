import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../workspace/domain/models.dart';
import '../../workspace/domain/workforce_repository.dart';
import '../../../core/errors/app_error.dart';
import '../domain/auth_repository.dart';

enum SessionStatus { loading, signedOut, ready, noAccess, error }

class SessionController extends ChangeNotifier {
  SessionController({required this.auth, required this.repository});
  final AuthRepository auth;
  final WorkforceRepository repository;
  SessionStatus status = SessionStatus.loading;
  List<Membership> memberships = const [];
  Membership? membership;
  String? error;
  bool recoveringPassword = false;
  bool _choosingPassword = false;
  bool _disposed = false;
  Object? _passwordUpdate;
  bool _signingOut = false;
  int _generation = 0;
  StreamSubscription<AuthSignal>? _subscription;
  Future<void>? _refreshInProgress;
  String? _refreshUserId;
  String? _sessionUserId;

  String? get email => auth.email;
  bool get needsPasswordChange =>
      recoveringPassword ||
      _choosingPassword ||
      (membership?.mustSetPassword ?? false);

  void beginPasswordChange() {
    // A verified first account can choose its password before an operator
    // bootstraps company access. This only opens Auth's password form; it does
    // not create or change a membership, and Auth still authorizes the update.
    if (!auth.hasSession || status != SessionStatus.noAccess) return;
    _choosingPassword = true;
    _notify();
  }

  Future<void> start() async {
    _subscription = auth.changes.listen(
      (signal) {
        if (_disposed || _signingOut) return;
        if (signal == AuthSignal.signedOut) {
          _clearSession();
          return;
        }
        _synchronizeIdentity();
        if (signal == AuthSignal.recovery) {
          recoveringPassword = true;
          _notify();
        }
        if (_passwordUpdate == null) {
          unawaited(refresh(showLoading: status != SessionStatus.ready));
        }
      },
      onError: (Object _) {
        membership = null;
        memberships = const [];
        status = SessionStatus.error;
        error =
            'Your session could not be refreshed. Check your connection or sign in again.';
        _notify();
      },
    );
    await refresh();
  }

  Future<void> refresh({bool showLoading = true}) {
    _synchronizeIdentity();
    if (_refreshInProgress != null && _refreshUserId == auth.userId) {
      return _refreshInProgress!;
    }
    _refreshUserId = auth.userId;
    final future = _load(showLoading: showLoading);
    _refreshInProgress = future;
    return future.whenComplete(() {
      if (identical(_refreshInProgress, future)) _refreshInProgress = null;
    });
  }

  Future<void> _load({required bool showLoading}) async {
    final generation = ++_generation;
    if (!auth.hasSession) {
      _clearSession();
      return;
    }
    final userId = auth.userId;
    final previousCompany = membership?.companyId;
    if (showLoading) {
      status = SessionStatus.loading;
      _notify();
    }
    try {
      await auth.validateSession();
      if (!_isCurrent(generation, userId)) return;
      // Accept pending invitations from email callbacks (deep links from Supabase)
      // This is critical for the invitation flow: email link → deep link received →
      // acceptInvitations() converts pending invitation to membership
      try {
        await repository.acceptInvitations();
      } on Object {
        // Invitation acceptance may fail if no pending invitations exist.
        // This is not fatal; continue with membership refresh.
        // Do not report this error; it's expected during normal login.
      }
      if (!_isCurrent(generation, userId)) return;
      final freshMemberships = await repository.memberships();
      if (!_isCurrent(generation, userId)) return;
      memberships = freshMemberships;
      membership =
          freshMemberships
              .where((item) => item.companyId == previousCompany)
              .firstOrNull ??
          freshMemberships.firstOrNull;
      status = membership == null
          ? SessionStatus.noAccess
          : SessionStatus.ready;
      error = null;
    } on Object catch (failure) {
      if (!_isCurrent(generation, userId)) return;
      memberships = const [];
      membership = null;
      status = SessionStatus.error;
      error = errorMessage(failure);
    }
    _notify();
  }

  void selectMembership(String id) {
    membership = memberships.firstWhere((member) => member.id == id);
    _notify();
  }

  Future<void> signIn(String email, String password) async {
    await auth.signIn(email, password);
    await refresh();
  }

  Future<void> signOut() async {
    _signingOut = true;
    try {
      await auth.signOut();
      _clearSession();
    } finally {
      // Supabase clears the local session before attempting remote revocation.
      // Even if that network request fails, never leave private screens visible.
      if (!auth.hasSession) _clearSession();
      _signingOut = false;
    }
  }

  Future<void> setPassword(String password, {String? nonce}) async {
    final operation = Object();
    final userId = auth.userId;
    _passwordUpdate = operation;
    try {
      await auth.updatePassword(password, nonce: nonce);
      if (_disposed || _passwordUpdate != operation || auth.userId != userId) {
        return;
      }
      await repository.completePasswordSetup();
      if (_disposed || _passwordUpdate != operation || auth.userId != userId) {
        return;
      }
      recoveringPassword = false;
      _choosingPassword = false;
      // A restore started before password setup may still contain the old flag.
      // Invalidate it so successful setup always reloads the current membership.
      _generation++;
      _refreshInProgress = null;
      await refresh();
    } finally {
      if (_passwordUpdate == operation) _passwordUpdate = null;
    }
  }

  bool _isCurrent(int generation, String? userId) =>
      !_disposed && generation == _generation && auth.userId == userId;

  void _synchronizeIdentity() {
    final userId = auth.userId;
    if (_sessionUserId == userId) return;
    // An invitation/recovery link can replace the Auth user without signing
    // out first. Remove all previous account state before any network await.
    _sessionUserId = userId;
    _generation++;
    _refreshInProgress = null;
    _passwordUpdate = null;
    memberships = const [];
    membership = null;
    recoveringPassword = false;
    _choosingPassword = false;
    error = null;
    status = auth.hasSession ? SessionStatus.loading : SessionStatus.signedOut;
    _notify();
  }

  void _clearSession() {
    _generation++;
    _refreshInProgress = null;
    _sessionUserId = null;
    _passwordUpdate = null;
    membership = null;
    memberships = const [];
    recoveringPassword = false;
    _choosingPassword = false;
    status = SessionStatus.signedOut;
    error = null;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
