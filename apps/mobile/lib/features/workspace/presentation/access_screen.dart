import 'package:flutter/material.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/models.dart';
import '../domain/workforce_repository.dart';
import 'invitation_dialog.dart';

class AccessScreen extends StatefulWidget {
  const AccessScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final WorkforceRepository repository;
  final Membership membership;
  @override
  State<AccessScreen> createState() => _AccessScreenState();
}

class _AccessScreenState extends State<AccessScreen> {
  Future<List<AccessMember>>? _future;
  Future<List<PendingInvitation>>? _invitations;
  String? _busyInvitation, _invitationError;
  final _deliveryKeys = <String, OperationKey>{};
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AccessScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.membership.id != widget.membership.id ||
        oldWidget.membership.role != widget.membership.role) {
      _load();
    }
  }

  void _load() {
    if (widget.membership.isAdmin) {
      _future = widget.repository.accessMembers(widget.membership.companyId);
      _invitations = widget.repository.pendingInvitations(
        widget.membership.companyId,
      );
    }
  }

  void _refresh() => setState(_load);
  Future<void> _invite() async {
    final sent = await showInvitationDialog(
      context,
      repository: widget.repository,
      membership: widget.membership,
    );
    if (sent && mounted) _refresh();
  }

  Future<void> _edit(AccessMember member) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _AccessDialog(repository: widget.repository, member: member),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('User access updated.')));
      _refresh();
    }
  }

  Future<void> _handleInvitation(
    PendingInvitation invitation, {
    required bool revoke,
  }) async {
    if (_busyInvitation != null) return;
    if (revoke) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Revoke invitation?'),
          content: Text(
            '${invitation.email} will no longer be able to use this invitation to join the company.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Revoke invitation'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted || _busyInvitation != null) return;
    }
    setState(() {
      _busyInvitation = invitation.id;
      _invitationError = null;
    });
    try {
      String message;
      if (revoke) {
        await widget.repository.revokeInvitation(invitation.id);
        message = 'Invitation revoked.';
      } else {
        final result = await widget.repository.invite(
          companyId: widget.membership.companyId,
          email: invitation.email,
          role: invitation.role,
          employeeId: invitation.employeeId,
          idempotencyKey: (_deliveryKeys[invitation.id] ??= OperationKey())
              .forPayload({'id': invitation.id}),
        );
        message = result['status'] == 'sending'
            ? 'Delivery is still in progress. Refresh shortly.'
            : result['existing_account'] == true
            ? 'An account already exists. Ask the recipient to sign in or reset their password.'
            : 'Invitation sent.';
      }
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      _refresh();
    } catch (error) {
      if (mounted) setState(() => _invitationError = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busyInvitation = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.membership.isAdmin) return const AccessDeniedPanel();
    return WorkspacePage(
      children: [
        PageHeader(
          title: 'User access',
          subtitle: 'Control who can sign in and what they can manage.',
          actions: [
            IconButton.filledTonal(
              onPressed: _refresh,
              tooltip: 'Refresh user access',
              icon: const Icon(Icons.refresh),
            ),
            FilledButton.icon(
              onPressed: _invite,
              icon: const Icon(Icons.person_add_alt_1_outlined),
              label: const Text('Invite user'),
            ),
          ],
        ),
        ContentCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.shield_outlined, color: Color(0xFF2864EC)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Administrators manage the company. Managers see assigned employees. Employees see their own records. Invite employee access from the employee profile.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        AsyncContent(
          future: _future!,
          onRetry: _refresh,
          builder: (members) {
            if (members.isEmpty) {
              return const MessagePanel(
                icon: Icons.manage_accounts_outlined,
                title: 'No accounts available',
                message: 'Refresh to check the latest company memberships.',
              );
            }
            return ContentCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < members.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFFEAF0FB),
                        foregroundColor: const Color(0xFF2864EC),
                        child: Icon(switch (members[i].role) {
                          AppRole.admin => Icons.admin_panel_settings_outlined,
                          AppRole.manager => Icons.supervisor_account_outlined,
                          AppRole.employee => Icons.person_outline,
                        }),
                      ),
                      title: Text(
                        '${members[i].displayName}${members[i].id == widget.membership.id ? ' (you)' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(members[i].role.label),
                            StatusPill(
                              active: members[i].status == 'active',
                              label: members[i].status == 'active'
                                  ? 'Active'
                                  : 'Disabled',
                            ),
                          ],
                        ),
                      ),
                      trailing: members[i].id == widget.membership.id
                          ? const Tooltip(
                              message:
                                  'Another administrator must change your access.',
                              child: Icon(Icons.lock_outline, size: 20),
                            )
                          : IconButton(
                              onPressed: () => _edit(members[i]),
                              tooltip:
                                  'Edit access for ${members[i].displayName}',
                              icon: const Icon(Icons.edit_outlined),
                            ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 28),
        const PageHeader(
          title: 'Pending invitations',
          subtitle:
              'Latest 100 invitations awaiting activation. Revoke an incorrect invitation before replacing it.',
        ),
        if (_invitationError != null) InlineError(_invitationError!),
        AsyncContent(
          future: _invitations!,
          onRetry: _refresh,
          builder: (invitations) => invitations.isEmpty
              ? const MessagePanel(
                  icon: Icons.mark_email_read_outlined,
                  title: 'No pending invitations',
                  message:
                      'New invitations appear here until accepted or revoked.',
                )
              : Column(
                  children: [
                    for (final invitation in invitations)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ContentCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                invitation.email,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '${invitation.role.label} · ${invitation.expiresAt.isBefore(DateTime.now()) ? 'Expired — revoke and invite again' : switch (invitation.deliveryStatus) {
                                        'sent' => 'Email sent; awaiting activation',
                                        'existing_account' => 'Existing account; recipient can sign in',
                                        'failed' => 'Email delivery failed — check SMTP configuration',
                                        _ => 'Delivery pending',
                                      }}',
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if ([
                                        'pending',
                                        'failed',
                                      ].contains(invitation.deliveryStatus) &&
                                      invitation.expiresAt.isAfter(
                                        DateTime.now(),
                                      ))
                                    OutlinedButton.icon(
                                      onPressed: _busyInvitation != null
                                          ? null
                                          : () => _handleInvitation(
                                              invitation,
                                              revoke: false,
                                            ),
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('Retry delivery'),
                                    ),
                                  TextButton.icon(
                                    onPressed: _busyInvitation != null
                                        ? null
                                        : () => _handleInvitation(
                                            invitation,
                                            revoke: true,
                                          ),
                                    icon: const Icon(Icons.cancel_outlined),
                                    label: Text(
                                      _busyInvitation == invitation.id
                                          ? 'Updating…'
                                          : 'Revoke',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _AccessDialog extends StatefulWidget {
  const _AccessDialog({required this.repository, required this.member});
  final WorkforceRepository repository;
  final AccessMember member;
  @override
  State<_AccessDialog> createState() => _AccessDialogState();
}

class _AccessDialogState extends State<_AccessDialog> {
  final _key = OperationKey();
  late AppRole _role;
  late bool _active;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _role = widget.member.role;
    _active = widget.member.status == 'active';
  }

  Future<void> _save() async {
    if (_saving) return;
    final status = _active ? 'active' : 'disabled';
    final key = _key.forPayload({
      'id': widget.member.id,
      'role': _role.name,
      'status': status,
      'version': widget.member.rowVersion,
    });
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.setAccess(widget.member, _role, status, key);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('Manage user access'),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) InlineError(_error!),
            Text(
              widget.member.displayName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            DropdownButtonFormField<AppRole>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: [
                for (final role in AppRole.values.where(
                  (role) =>
                      role != AppRole.employee ||
                      widget.member.employeeId != null ||
                      widget.member.role == AppRole.employee,
                ))
                  DropdownMenuItem(value: role, child: Text(role.label)),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _role = value);
                    },
            ),
            const SizedBox(height: 16),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Allow company access'),
              subtitle: const Text(
                'Disabling access keeps employment history.',
              ),
              value: _active,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _active = value),
            ),
            const SizedBox(height: 12),
            Text(switch (_role) {
              AppRole.admin =>
                'This role can manage all employees and user access in the company.',
              AppRole.manager =>
                'This role can view assigned employees. Assign their team from employee profiles.',
              AppRole.employee =>
                'This role can view only its linked employee record.',
            }, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save access'),
        ),
      ],
    ),
  );
}
