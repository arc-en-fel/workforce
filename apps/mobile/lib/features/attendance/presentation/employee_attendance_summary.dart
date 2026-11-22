import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/attendance_models.dart';
import 'attendance_widgets.dart';

class EmployeeAttendanceSummary extends StatelessWidget {
  const EmployeeAttendanceSummary({super.key, required this.data});
  final Json data;
  @override
  Widget build(BuildContext context) {
    final settings = object(data['settings']),
        employee = object(data['employee']);
    final policy = object(settings['policy']),
        manual = object(data['manual_session']);
    final record = AttendanceRecord(object(data['record']));
    final pending = objects(data['pending']);
    final last = object(data['last_request']);
    final openGps = data['open_session'] == true;
    final openManual = manual.isNotEmpty && manual['closed_at'] == null;
    final manualSupported = data.containsKey('manual_session');
    final manualEnabled =
        manualSupported && (policy['manual_enabled'] == true || openManual);
    final eligible = data['eligible'] == true;
    final branchActive = objects(
      settings['branches'],
    ).any((b) => b['id'] == employee['branch_id'] && b['is_active'] == true);
    final workplace = objects(settings['workplaces']).any(
      (w) => w['branch_id'] == employee['branch_id'] && w['is_active'] == true,
    );
    final gpsEnabled =
        policy['gps_enabled'] == true && branchActive && workplace;
    final date = record.data['work_date'] ?? settings['company_today'];
    return ContentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your attendance today',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text('$date \u00b7 ${settings['timezone']}'),
          if (date != settings['company_today'])
            const Text('An open session belongs to its original check-in day.'),
          AttendanceBadge(record.status),
          Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              Text('Check-in: ${record.punchIn ?? 'Not recorded'}'),
              Text('Check-out: ${record.punchOut ?? 'Not recorded'}'),
              Text('Working hours: ${minutesLabel(record.workedMinutes)}'),
            ],
          ),
          if (data['attendance_method'] != null)
            Text('Method: ${data['attendance_method']}'),
          const SizedBox(height: 12),
          Text(
            pending.isNotEmpty
                ? '${pending.length} request(s) pending review'
                : last.isNotEmpty
                ? 'Latest request: ${last['status']}'
                : 'No pending requests',
          ),
          if (openManual)
            const Text(
              'Manual check-in captured. Check out to submit both times for Admin approval.',
            ),
          if (!eligible)
            const Text(
              'An active linked employee profile is required to check in.',
            ),
          if (record.locked) const Text('This attendance day is locked.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: eligible && gpsEnabled && !openManual
                    ? () => context.go('/geo')
                    : null,
                icon: const Icon(Icons.my_location),
                label: Text(
                  openGps
                      ? 'GPS Check Out'
                      : record.status == 'unmarked'
                      ? 'GPS Check In'
                      : 'GPS details',
                ),
              ),
              OutlinedButton.icon(
                onPressed: eligible && manualEnabled && !openGps
                    ? () => context.go('/attendance/manual')
                    : null,
                icon: const Icon(Icons.punch_clock_outlined),
                label: Text(
                  openManual
                      ? 'Manual Check Out'
                      : record.status == 'unmarked'
                      ? 'Manual Check In'
                      : 'Manual details',
                ),
              ),
            ],
          ),
          if (!gpsEnabled)
            const Text(
              'GPS requires an enabled policy and an active workplace assigned to your branch.',
            ),
          if (openManual)
            const Text(
              'Finish or cancel your manual session before using GPS.',
            ),
          if (!manualSupported)
            const Text(
              'Manual check-in/out is not enabled in this workspace yet.',
            ),
          if (manualSupported && !manualEnabled)
            const Text('Company policy has disabled manual check-in.'),
          if (openGps)
            const Text(
              'Complete your open GPS session before starting manual attendance.',
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (employee['id'] != null)
                OutlinedButton(
                  onPressed: () => context.go(
                    '/attendance/employee/${employee['id']}?date=$date',
                  ),
                  child: const Text('History / Request Correction'),
                ),
              TextButton(
                onPressed: () => context.go('/attendance/approvals'),
                child: const Text('Approval status'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
