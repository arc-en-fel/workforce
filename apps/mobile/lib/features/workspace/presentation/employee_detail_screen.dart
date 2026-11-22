import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/models.dart';
import '../domain/workforce_repository.dart';
import 'employee_profile_card.dart';
import 'invitation_dialog.dart';

class EmployeeDetailScreen extends StatefulWidget {
  const EmployeeDetailScreen({
    super.key,
    required this.repository,
    required this.membership,
    required this.employeeId,
  });
  final WorkforceRepository repository;
  final Membership membership;
  final String employeeId;
  @override
  State<EmployeeDetailScreen> createState() => _EmployeeDetailScreenState();
}

class _EmployeeDetailScreenState extends State<EmployeeDetailScreen> {
  late Future<Employee> _future;
  final _deactivateKey = OperationKey();
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant EmployeeDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.employeeId != widget.employeeId ||
        oldWidget.membership.id != widget.membership.id ||
        oldWidget.membership.role != widget.membership.role) {
      _load();
    }
  }

  void _load() {
    _error = null;
    _future = widget.repository.employee(widget.employeeId);
  }

  void _refresh() => setState(_load);
  Future<void> _deactivate(Employee employee) async {
    if (_busy || !widget.membership.isAdmin) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Deactivate employee?'),
        content: Text(
          '${employee.fullName} will be marked inactive. Any linked app access will be disabled. Their employee record and history will be retained.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Deactivate'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.deactivateEmployee(
        employee,
        _deactivateKey.forPayload({
          'id': employee.id,
          'version': employee.rowVersion,
        }),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Employee deactivated and linked access disabled.'),
        ),
      );
      _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _invite(Employee employee) async {
    if (_busy) return;
    setState(() => _busy = true);
    await showInvitationDialog(
      context,
      repository: widget.repository,
      membership: widget.membership,
      employee: employee,
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => WorkspacePage(
    maxWidth: 1000,
    children: [
      PageHeader(
        title: 'Employee profile',
        subtitle: 'Employment details and account access.',
        actions: [
          TextButton.icon(
            onPressed: _busy
                ? null
                : () => context.go(
                    widget.membership.canViewDirectory
                        ? '/employees'
                        : '/profile',
                  ),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Back'),
          ),
          IconButton.filledTonal(
            onPressed: _busy ? null : _refresh,
            tooltip: 'Refresh employee',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      if (_error != null) InlineError(_error!),
      AsyncContent(
        future: _future,
        onRetry: _refresh,
        builder: (employee) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EmployeeProfileCard(
              employee: employee,
              showPrivate:
                  widget.membership.isAdmin ||
                  employee.membershipId == widget.membership.id,
            ),
            if (widget.membership.isAdmin && employee.isActive) ...[
              const SizedBox(height: 24),
              ContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Manage employee',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () => context.go(
                                  '/employees/${employee.id}/edit',
                                ),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Edit details'),
                        ),
                        if (employee.membershipId == null)
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _invite(employee),
                            icon: const Icon(Icons.mail_outline),
                            label: const Text('Invite app access'),
                          ),
                        if (employee.membershipId != widget.membership.id)
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _deactivate(employee),
                            style: TextButton.styleFrom(
                              foregroundColor: Theme.of(
                                context,
                              ).colorScheme.error,
                            ),
                            icon: const Icon(Icons.person_off_outlined),
                            label: const Text('Deactivate'),
                          ),
                      ],
                    ),
                    if (employee.membershipId != null) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'This record is linked to an app account. Role and access changes are managed in User access.',
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}
