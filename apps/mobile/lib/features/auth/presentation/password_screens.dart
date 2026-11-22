import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/validation/validators.dart';
import '../application/session_controller.dart';
import '../domain/auth_repository.dart';
import 'auth_frame.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, required this.session});
  final SessionController session;
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false, _sent = false;
  String? _error;
  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.auth.requestPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } on Object catch (failure) {
      if (mounted) setState(() => _error = errorMessage(failure));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthFrame(
    title: _sent ? 'Check your inbox' : 'Reset your password',
    subtitle: _sent
        ? 'If an account exists for this email, we have sent a recovery link. Open it on this device to choose a new password.'
        : 'Enter your work email and we will send a recovery link.',
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) AuthError(_error!),
          if (!_sent) ...[
            TextFormField(
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Work email'),
              validator: (value) => Validators.email(value),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _send,
              child: Text(_busy ? 'Sending…' : 'Send recovery link'),
            ),
          ],
          const SizedBox(height: 12),
          TextButton(
            onPressed: _busy ? null : () => context.go('/login'),
            child: const Text('Back to sign in'),
          ),
        ],
      ),
    ),
  );
}

class SetPasswordScreen extends StatefulWidget {
  const SetPasswordScreen({super.key, required this.session});
  final SessionController session;
  @override
  State<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends State<SetPasswordScreen> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final _nonce = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _needsVerification = false;
  bool _verificationSent = false;
  String? _error;
  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    _nonce.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.setPassword(
        _password.text,
        nonce: _needsVerification ? _nonce.text.trim() : null,
      );
      if (mounted) context.go('/home');
    } on PasswordVerificationRequired {
      if (!mounted) return;
      setState(() => _needsVerification = true);
      await _requestCode();
    } on Object catch (failure) {
      if (mounted) setState(() => _error = errorMessage(failure));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestCode() async {
    try {
      await widget.session.auth.requestPasswordChangeVerification();
      if (mounted) setState(() => _verificationSent = true);
    } on Object catch (failure) {
      if (mounted) setState(() => _error = errorMessage(failure));
    }
  }

  Future<void> _resendCode() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    await _requestCode();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => AuthFrame(
    title: 'Choose your password',
    subtitle:
        'Use a unique password with at least 12 characters to secure your account.',
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) AuthError(_error!),
          TextFormField(
            key: const Key('new_password'),
            controller: _password,
            enabled: !_busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(labelText: 'New password'),
            validator: Validators.password,
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _confirmation,
            enabled: !_busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'Confirm password'),
            validator: (value) =>
                value == _password.text ? null : 'The passwords do not match.',
          ),
          const SizedBox(height: 24),
          if (_needsVerification) ...[
            Text(
              _verificationSent
                  ? 'Enter the verification code sent to your email to confirm this password change.'
                  : 'Verify your email before changing your password. Request a code to continue.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('password_verification_code'),
              controller: _nonce,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              decoration: const InputDecoration(labelText: 'Verification code'),
              validator: (value) => (value?.trim().isEmpty ?? true)
                  ? 'Enter the verification code.'
                  : null,
            ),
            TextButton(
              onPressed: _busy ? null : _resendCode,
              child: Text(
                _verificationSent
                    ? 'Send another code'
                    : 'Send verification code',
              ),
            ),
            const SizedBox(height: 16),
          ],
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Saving…' : 'Save password'),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    try {
                      await widget.session.signOut();
                    } on Object catch (failure) {
                      if (mounted) {
                        setState(() => _error = errorMessage(failure));
                      }
                    }
                  },
            child: const Text('Sign out'),
          ),
        ],
      ),
    ),
  );
}
