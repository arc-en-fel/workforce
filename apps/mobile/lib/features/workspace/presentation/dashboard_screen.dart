import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../attendance/domain/attendance_repository.dart';
import '../../attendance/presentation/workforce_home_tools.dart';
import '../domain/models.dart';
import '../domain/workforce_repository.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.repository,
    required this.attendance,
    required this.membership,
  });
  final WorkforceRepository repository;
  final AttendanceRepository attendance;
  final Membership membership;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Future<DashboardData>? _summary;
  Future<Employee>? _profile;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.membership.id != widget.membership.id ||
        oldWidget.membership.role != widget.membership.role) {
      _load();
    }
  }

  void _load() {
    if (widget.membership.role == AppRole.employee) {
      final id = widget.membership.employeeId;
      _profile = id == null ? null : widget.repository.employee(id);
    } else {
      _summary = widget.repository.dashboard(widget.membership.companyId);
    }
  }

  void _refresh() => setState(_load);
  @override
  Widget build(BuildContext context) => WorkspacePage(
    children: [
      PageHeader(
        title: 'Welcome, ${widget.membership.displayName.split(' ').first}',
        subtitle:
            '${widget.membership.companyName} · ${widget.membership.role.label} workspace',
        actions: [
          IconButton.filledTonal(
            onPressed: _refresh,
            tooltip: 'Refresh overview',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      if (widget.membership.role == AppRole.employee)
        if (_profile == null)
          const MessagePanel(
            icon: Icons.badge_outlined,
            title: 'Your profile is being prepared',
            message:
                'Ask your administrator to link your employee profile to this account.',
          )
        else
          AsyncContent(
            future: _profile!,
            onRetry: _refresh,
            builder: (employee) => _EmployeeWelcome(employee: employee),
          )
      else
        AsyncContent(
          future: _summary!,
          onRetry: _refresh,
          builder: (data) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final metrics = <(String, int, IconData)>[
                    (
                      widget.membership.isAdmin ? 'Employees' : 'Your team',
                      data.totalEmployees,
                      Icons.people_outline,
                    ),
                    (
                      'Active employees',
                      data.activeEmployees,
                      Icons.person_outline,
                    ),
                    (
                      'Inactive employees',
                      data.inactiveEmployees,
                      Icons.person_off_outlined,
                    ),
                    if (data.totalBranches != null)
                      (
                        widget.membership.isAdmin
                            ? 'Active branches'
                            : 'Team branches',
                        data.totalBranches!,
                        Icons.apartment_outlined,
                      ),
                  ];
                  final columns = constraints.maxWidth < 400
                      ? 1
                      : constraints.maxWidth < 900
                      ? 2
                      : metrics.length;
                  final width =
                      (constraints.maxWidth - (columns - 1) * 16) / columns;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: metrics
                        .map(
                          (metric) => SizedBox(
                            width: width,
                            child: ContentCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    metric.$3,
                                    color: const Color(0xFF2864EC),
                                  ),
                                  const SizedBox(height: 24),
                                  Text(
                                    '${metric.$2}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineLarge
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    metric.$1,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
              WorkforceHomeTools(
                key: ValueKey(_summary),
                repository: widget.attendance,
                membership: widget.membership,
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recently added',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go('/employees'),
                    child: const Text('View all'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (data.recentEmployees.isEmpty)
                MessagePanel(
                  icon: Icons.people_outline,
                  title: widget.membership.isAdmin
                      ? 'Build your employee directory'
                      : 'No employees assigned yet',
                  message: widget.membership.isAdmin
                      ? 'Add an employee to keep their work details and assignments in one place.'
                      : 'Employees assigned to you will appear here.',
                  action: widget.membership.isAdmin
                      ? FilledButton.icon(
                          onPressed: () => context.go('/employees/new'),
                          icon: const Icon(Icons.add),
                          label: const Text('Add employee'),
                        )
                      : null,
                )
              else
                ContentCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < data.recentEmployees.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        EmployeeTile(
                          employee: data.recentEmployees[i],
                          onTap: () => context.go(
                            '/employees/${data.recentEmployees[i].id}',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      if (widget.membership.role == AppRole.employee)
        WorkforceHomeTools(
          key: ValueKey(_profile),
          repository: widget.attendance,
          membership: widget.membership,
        ),
    ],
  );
}

class _EmployeeWelcome extends StatelessWidget {
  const _EmployeeWelcome({required this.employee});
  final Employee employee;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: const Color(0xFF12243A),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.badge_outlined,
              color: Color(0xFF9AB9FF),
              size: 36,
            ),
            const SizedBox(height: 24),
            Text(
              employee.fullName,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              employee.jobTitle?.isNotEmpty == true
                  ? employee.jobTitle!
                  : 'Employee',
              style: const TextStyle(color: Color(0xFFCFD9E9)),
            ),
            const SizedBox(height: 20),
            StatusPill(active: employee.isActive),
          ],
        ),
      ),
      const SizedBox(height: 24),
      ContentCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your employment',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 24),
            DetailField(label: 'Employee ID', value: employee.employeeCode),
            DetailField(
              label: 'Branch',
              value: employee.branchName ?? 'Not assigned',
            ),
            DetailField(
              label: 'Manager',
              value: employee.managerName ?? 'Not assigned',
            ),
            DetailField(
              label: 'Joined',
              value: DateFormat.yMMMd().format(employee.hireDate),
            ),
            OutlinedButton.icon(
              onPressed: () => context.go('/profile'),
              icon: const Icon(Icons.person_outline),
              label: const Text('View my profile'),
            ),
          ],
        ),
      ),
    ],
  );
}
