import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../core/widgets/workspace_widgets.dart';
import '../features/workspace/domain/models.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.membership});
  final Membership membership;
  @override
  Widget build(BuildContext context) => WorkspacePage(
    children: [
      PageHeader(
        title: 'Settings',
        subtitle: '${membership.companyName} \u00b7 ${membership.role.label}',
      ),
      ContentCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('My profile'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/profile'),
            ),
            ListTile(
              leading: const Icon(Icons.event_available_outlined),
              title: const Text('Leave'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/leave'),
            ),
            ListTile(
              leading: const Icon(Icons.savings_outlined),
              title: Text(membership.isAdmin ? 'Advances' : 'My advances'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                if (membership.isAdmin) {
                  context.go('/advances');
                } else {
                  context.go('/my-advances');
                }
              },
            ),
            if (membership.role != AppRole.manager)
              ListTile(
                leading: const Icon(Icons.payments_outlined),
                title: Text(membership.isAdmin ? 'Payroll' : 'My salary'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/payroll'),
              ),
            ListTile(
              leading: const Icon(Icons.account_balance_outlined),
              title: Text(membership.isAdmin ? 'Loans' : 'My loans'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                if (membership.isAdmin) {
                  context.go('/loans');
                } else {
                  context.go('/my-loans');
                }
              },
            ),
            if (membership.canViewDirectory)
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: Text(membership.isAdmin ? 'Employees' : 'My team'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/employees'),
              ),
            if (membership.isAdmin) ...[
              ListTile(
                leading: const Icon(Icons.apartment_outlined),
                title: const Text('Branches'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/branches'),
              ),
              ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: const Text('Access'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/access'),
              ),
              ListTile(
                leading: const Icon(Icons.tune),
                title: const Text('Attendance policy and workplaces'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/attendance/settings'),
              ),
            ],
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('Change password'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/set-password'),
            ),
          ],
        ),
      ),
    ],
  );
}
