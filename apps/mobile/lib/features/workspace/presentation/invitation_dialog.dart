import 'package:flutter/material.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/validation/validators.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/models.dart';
import '../domain/workforce_repository.dart';

Future<bool> showInvitationDialog(
  BuildContext context, {
  required WorkforceRepository repository,
  required Membership membership,
  Employee? employee,
}) async {
  if (!membership.isAdmin) return false;
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _InvitationDialog(
          repository: repository,
          membership: membership,
          employee: employee,
        ),
      ) ??
      false;
}

class _InvitationDialog extends StatefulWidget {
  const _InvitationDialog({
    required this.repository,
    required this.membership,
    this.employee,
  });
  final WorkforceRepository repository;
  final Membership membership;
  final Employee? employee;
  @override
  State<_InvitationDialog> createState() => _InvitationDialogState();
}

class _InvitationDialogState extends State<_InvitationDialog> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _key = OperationKey();
  late AppRole _role;
  bool _saving = false;
  String? _error, _success;
  @override
  void initState() {
    super.initState();
    _email.text = widget.employee?.email ?? '';
    _role = widget.employee == null ? AppRole.manager : AppRole.employee;
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_saving || !_form.currentState!.validate()) return;
    final payload = {
      'email': _email.text.trim().toLowerCase(),
      'role': _role.name,
      'employee_id': widget.employee?.id,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.repository.invite(
        companyId: widget.membership.companyId,
        email: payload['email']!,
        role: _role,
        idempotencyKey: _key.forPayload(payload),
        employeeId: widget.employee?.id,
      );
      if (!mounted) return;
      setState(
        () => _success = result['status'] == 'sending'
            ? 'The invitation is being delivered. Check again shortly before sending another request.'
            : result['existing_account'] == true
            ? 'This email already has a verified account. The recipient should sign in with their existing password to accept the invitation and gain access to the company.'
            : 'Invitation sent successfully. The recipient will receive an email with a link to set up their password and access the app.',
      );
    } catch (error) {
      if (mounted) {
        String message = errorMessage(error);
        // Improve error messages for common invitation failures
        if (message.contains('Email delivery failed') ||
            message.contains('502') ||
            message.contains('503')) {
          message =
              'Email delivery failed. Your administrator must configure a custom SMTP provider in Supabase Auth settings. See docs/email-delivery-configuration.md for setup instructions.';
        } else if (message.contains('INVITATION_RETRY_LIMIT')) {
          message =
              'Too many delivery attempts. Contact your administrator to check logs and resolve the underlying issue before retrying.';
        } else if (message.contains('INVITATION_DELIVERY_UNAVAILABLE') ||
            message.contains('500')) {
          message =
              'Delivery system temporarily unavailable. Check your internet connection and try again in a moment.';
        } else if (message.contains('INVITATION_NO_LONGER_PENDING') ||
            message.contains('expired')) {
          message =
              'This invitation has expired or been revoked. Create a new invitation.';
        } else if (message.contains('ACCOUNT_ALREADY_MEMBER')) {
          message =
              'This email already has access to the company. They can sign in with their existing account.';
        }
        setState(() => _error = message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(
        _success == null
            ? 'Invite to ${widget.membership.companyName}'
            : 'Invitation ready',
      ),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: _success != null
            ? Text(_success!)
            : Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) InlineError(_error!),
                    Text(
                      widget.employee == null
                          ? 'Invite an administrator or manager. Invite employees from their individual employee record.'
                          : 'This invitation links verified access to ${widget.employee!.fullName}.',
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _email,
                      enabled: !_saving,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                      ),
                      validator: Validators.email,
                    ),
                    const SizedBox(height: 20),
                    DropdownButtonFormField<AppRole>(
                      initialValue: _role,
                      decoration: const InputDecoration(
                        labelText: 'Access role',
                      ),
                      items: [
                        for (final role in AppRole.values.where(
                          (role) =>
                              widget.employee != null ||
                              role != AppRole.employee,
                        ))
                          DropdownMenuItem(
                            value: role,
                            child: Text(role.label),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) {
                              if (value != null) setState(() => _role = value);
                            },
                    ),
                    const SizedBox(height: 16),
                    Text(switch (_role) {
                      AppRole.admin =>
                        'Administrators manage employees, branches and user access across the company.',
                      AppRole.manager =>
                        'Managers can view employees assigned to them. Team assignments are managed separately.',
                      AppRole.employee =>
                        'Employees can view only their own work profile.',
                    }, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
      ),
      actions: _success != null
          ? [
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Done'),
              ),
            ]
          : [
              TextButton(
                onPressed: _saving
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: _saving ? null : _send,
                child: Text(_saving ? 'Sending…' : 'Send invitation'),
              ),
            ],
    ),
  );
}
