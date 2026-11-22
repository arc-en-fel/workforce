import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/models.dart';

class EmployeeProfileCard extends StatelessWidget {
  const EmployeeProfileCard({
    super.key,
    required this.employee,
    required this.showPrivate,
  });
  final Employee employee;
  final bool showPrivate;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ContentCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 18,
              runSpacing: 16,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: const Color(0xFFEAF0FB),
                  foregroundColor: const Color(0xFF2864EC),
                  child: Text(
                    employee.initials,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      employee.employeeCode,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: const Color(0xFF65748B),
                      ),
                    ),
                    const SizedBox(height: 8),
                    StatusPill(active: employee.isActive),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              employee.fullName,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              employee.jobTitle?.isNotEmpty == true
                  ? employee.jobTitle!
                  : 'Job title not specified',
            ),
            const Divider(height: 48),
            LayoutBuilder(
              builder: (context, constraints) {
                final fields = [
                  DetailField(
                    label: 'Branch',
                    value: employee.branchName ?? 'Not assigned',
                  ),
                  DetailField(
                    label: 'Manager',
                    value: employee.managerName ?? 'Not assigned',
                  ),
                  DetailField(
                    label: 'Employment type',
                    value:
                        '${employee.employmentType[0].toUpperCase()}${employee.employmentType.substring(1)}',
                  ),
                  DetailField(
                    label: 'Joining date',
                    value: DateFormat.yMMMd().format(employee.hireDate),
                  ),
                  if (employee.endDate != null)
                    DetailField(
                      label: 'Employment end date',
                      value: DateFormat.yMMMd().format(employee.endDate!),
                    ),
                ];
                final width = constraints.maxWidth < 550
                    ? constraints.maxWidth
                    : (constraints.maxWidth - 24) / 2;
                return Wrap(
                  spacing: 24,
                  children: fields
                      .map((field) => SizedBox(width: width, child: field))
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
      if (showPrivate) ...[
        const SizedBox(height: 24),
        ContentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.lock_outline,
                    size: 20,
                    color: Color(0xFF65748B),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Private contact details',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              DetailField(
                label: 'Email address',
                value: employee.email ?? 'Not provided',
              ),
              DetailField(
                label: 'Phone number',
                value: employee.phone ?? 'Not provided',
              ),
              Text(
                'Visible to this employee and company administrators.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: const Color(0xFF65748B)),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}
