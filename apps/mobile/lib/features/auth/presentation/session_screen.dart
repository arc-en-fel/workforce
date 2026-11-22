import 'package:flutter/material.dart';
import '../../../core/errors/app_error.dart';
import '../application/session_controller.dart';
import 'auth_frame.dart';

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.session});
  final SessionController session;
  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  String? _error;
  bool _busy = false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) => _buildContent(context),
  );

  Widget _buildContent(BuildContext context) {
    final loading = widget.session.status == SessionStatus.loading;
    final failed = widget.session.status == SessionStatus.error;
    return AuthFrame(
      title: loading
          ? 'Opening your workspace'
          : failed
          ? 'Connection interrupted'
          : 'Your account is ready',
      subtitle: loading
          ? 'Checking your current company access…'
          : failed
          ? widget.session.error ?? 'Check your connection and try again.'
          : 'There is no active company access for this account. Ask your administrator to send an invitation to ${widget.session.email ?? 'your verified email'}.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) AuthError(_error!),
          if (loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            FilledButton(
              onPressed: _busy ? null : () => widget.session.refresh(),
              child: Text(failed ? 'Try again' : 'Check invitation'),
            ),
            if (widget.session.status == SessionStatus.noAccess) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _busy ? null : widget.session.beginPasswordChange,
                child: const Text('Set or change password'),
              ),
            ],
            const SizedBox(height: 12),
            TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() {
                        _busy = true;
                        _error = null;
                      });
                      try {
                        await widget.session.signOut();
                      } on Object catch (failure) {
                        if (mounted) {
                          setState(() => _error = errorMessage(failure));
                        }
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              child: const Text('Sign out'),
            ),
          ],
        ],
      ),
    );
  }
}
