import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../workspace/domain/models.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';
import 'attendance_widgets.dart';

class WorkforceHomeTools extends StatefulWidget {
  const WorkforceHomeTools({
    super.key,
    required this.repository,
    required this.membership,
  });
  final AttendanceRepository repository;
  final Membership membership;
  @override
  State<WorkforceHomeTools> createState() => _WorkforceHomeToolsState();
}

class _WorkforceHomeToolsState extends State<WorkforceHomeTools> {
  late Future<AttendanceDay> _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.day(widget.membership.companyId);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.membership;
    final modules = <(String, IconData, String?)>[
      if (m.canViewDirectory)
        (
          m.isAdmin ? 'Staff List' : 'My team',
          Icons.people_outline,
          '/employees',
        ),
      ('Attendance', Icons.calendar_month_outlined, '/attendance'),
      ('Geo', Icons.my_location, '/geo'),
      if (m.role == AppRole.employee)
        (
          'Manual Check In / Out',
          Icons.punch_clock_outlined,
          '/attendance/manual',
        ),
      (
        m.role == AppRole.employee ? 'My requests' : 'My Approvals',
        Icons.fact_check_outlined,
        '/attendance/approvals',
      ),
      ('Leave', Icons.event_available_outlined, '/leave'),
      ('Expense Claims', Icons.receipt_long_outlined, null),
      ('Loans', Icons.account_balance_outlined, null),
      if (m.role != AppRole.manager)
        (
          m.isAdmin ? 'Payroll' : 'My salary',
          Icons.payments_outlined,
          '/payroll',
        ),
      ('Reports', Icons.bar_chart, null),
      ('Manage Work', Icons.work_outline, null),
      ('Broadcast Messages', Icons.campaign_outlined, null),
      ('Notifications', Icons.notifications_outlined, null),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                'Attendance today',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              onPressed: () => setState(_load),
              tooltip: 'Refresh today',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AsyncContent(
          future: _future,
          onRetry: () => setState(_load),
          builder: (data) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${data.date} \u00b7 ${data.timezone}'),
              const SizedBox(height: 12),
              AttendanceMetrics(
                summary: {...data.summary, 'pending': data.pendingTotal},
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text('Your workspace', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, bounds) {
            final columns = bounds.maxWidth < 500
                ? 2
                : bounds.maxWidth < 900
                ? 3
                : 4;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final item in modules)
                  SizedBox(
                    width: (bounds.maxWidth - 12 * (columns - 1)) / columns,
                    child: Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: item.$3 == null
                            ? null
                            : () => context.go(item.$3!),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                item.$2,
                                color: item.$3 == null
                                    ? Colors.blueGrey
                                    : Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(height: 14),
                              Text(
                                item.$1,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.$3 == null ? 'Unavailable' : 'Open',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        Text('Quick actions', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (m.isAdmin)
              FilledButton.icon(
                onPressed: () => context.go('/employees/new'),
                icon: const Icon(Icons.person_add_outlined),
                label: const Text('Add Staff'),
              ),
            if (m.isAdmin)
              OutlinedButton.icon(
                onPressed: () => context.go('/attendance'),
                icon: const Icon(Icons.edit_calendar_outlined),
                label: const Text('Mark Attendance'),
              ),
            if (m.isAdmin)
              OutlinedButton(
                onPressed: () => context.go('/branches'),
                child: const Text('Branches'),
              ),
            if (m.isAdmin)
              OutlinedButton(
                onPressed: () => context.go('/access'),
                child: const Text('Access'),
              ),
            if (m.role != AppRole.employee) ...[
              for (final label in [
                'Fine Approval',
                'Roster Schedule',
                'Employee Reviews',
                'Goals',
              ])
                OutlinedButton(
                  onPressed: null,
                  child: Text('$label \u00b7 Unavailable'),
                ),
            ],
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
