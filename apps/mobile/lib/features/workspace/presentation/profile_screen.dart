import 'package:flutter/material.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/models.dart';
import '../domain/workforce_repository.dart';
import 'employee_profile_card.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final WorkforceRepository repository;
  final Membership membership;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Future<Employee>? _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.membership.id != widget.membership.id ||
        oldWidget.membership.employeeId != widget.membership.employeeId) {
      _load();
    }
  }

  void _load() {
    final id = widget.membership.employeeId;
    _future = id == null ? null : widget.repository.employee(id);
  }

  void _refresh() => setState(_load);
  @override
  Widget build(BuildContext context) => WorkspacePage(
    maxWidth: 1000,
    children: [
      PageHeader(
        title: 'My profile',
        subtitle: 'Your work details and company membership.',
        actions: [
          if (_future != null)
            IconButton.filledTonal(
              onPressed: _refresh,
              tooltip: 'Refresh profile',
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      if (_future != null) ...[
        AsyncContent(
          future: _future!,
          onRetry: _refresh,
          builder: (employee) =>
              EmployeeProfileCard(employee: employee, showPrivate: true),
        ),
        const SizedBox(height: 24),
      ],
      ContentCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Company membership',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 24),
            DetailField(label: 'Name', value: widget.membership.displayName),
            DetailField(label: 'Company', value: widget.membership.companyName),
            DetailField(
              label: 'Access role',
              value: widget.membership.role.label,
            ),
            DetailField(
              label: 'Company timezone',
              value: widget.membership.companyTimezone,
            ),
            if (_future == null)
              const Text(
                'This account does not have a linked employee record.',
              ),
            const SizedBox(height: 8),
            Text(
              'Contact your administrator if your employment details need updating.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: const Color(0xFF65748B)),
            ),
          ],
        ),
      ),
    ],
  );
}
