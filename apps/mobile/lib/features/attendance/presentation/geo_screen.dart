import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../workspace/domain/models.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';
import '../domain/location_service.dart';
import '../application/punch_controller.dart';
import 'attendance_widgets.dart';

class GeoScreen extends StatefulWidget {
  const GeoScreen({
    super.key,
    required this.repository,
    required this.location,
    required this.membership,
  });
  final AttendanceRepository repository;
  final LocationService location;
  final Membership membership;
  @override
  State<GeoScreen> createState() => _GeoScreenState();
}

class _GeoScreenState extends State<GeoScreen> {
  late Future<Json> _future;
  late final PunchController _controller;
  @override
  void initState() {
    super.initState();
    _controller = PunchController(
      repository: widget.repository,
      location: widget.location,
      company: widget.membership.companyId,
    );
    _load();
  }

  void _load() {
    _future = widget.repository.self(widget.membership.companyId);
  }

  void _refresh() => setState(_load);
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _punch(String kind) async {
    final saved = await _controller.submit(kind);
    if (mounted && saved) _refresh();
  }

  @override
  Widget build(BuildContext context) => WorkspacePage(
    children: [
      PageHeader(
        title: 'Geo attendance',
        subtitle: 'Check in and out with your current location',
        actions: [
          if (widget.membership.isAdmin)
            TextButton(
              onPressed: () => context.go('/attendance/settings'),
              child: const Text('Configure workplaces'),
            ),
          IconButton(
            onPressed: _refresh,
            tooltip: 'Refresh GPS attendance',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      const ContentCard(
        child: Text(
          'Location is captured only when you tap a punch button. Your coordinates and accuracy are shared with authorized attendance reviewers. There is no background tracking. GPS supports review and does not prove identity.',
        ),
      ),
      const SizedBox(height: 20),
      AsyncContent(
        future: _future,
        onRetry: _refresh,
        builder: (data) {
          final settings = object(data['settings']),
              policy = object(settings['policy']),
              employee = object(data['employee']);
          final record = AttendanceRecord(object(data['record'])),
              pending = objects(data['pending']);
          final workplace = objects(settings['workplaces']).where(
            (w) =>
                w['branch_id'] == employee['branch_id'] &&
                w['is_active'] == true,
          );
          final configured =
              policy['gps_enabled'] == true && workplace.isNotEmpty;
          final manual = object(data['manual_session']);
          final manualOpen = manual.isNotEmpty && manual['closed_at'] == null;
          final open = data['open_session'] == true;
          final eligible = data['eligible'] == true;
          final available =
              eligible &&
              !manualOpen &&
              configured &&
              pending.isEmpty &&
              !record.locked &&
              (open || record.status == 'unmarked');
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      employee['full_name'] as String? ??
                          'No linked employee profile',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(
                      '${record.data['work_date'] ?? settings['company_today']} \u00b7 ${settings['timezone']}',
                    ),
                    AttendanceBadge(record.status),
                    DetailField(
                      label: 'Check-in',
                      value: record.punchIn ?? 'Not recorded',
                    ),
                    DetailField(
                      label: 'Check-out',
                      value: record.punchOut ?? 'Not recorded',
                    ),
                    DetailField(
                      label: 'Working time',
                      value: minutesLabel(record.workedMinutes),
                    ),
                    if (manualOpen)
                      const Text(
                        'A manual check-in is open. Finish or cancel it in Manual attendance before using GPS.',
                      ),
                    if (!eligible)
                      const Text(
                        'An active linked employee profile is required to punch. Contact your administrator.',
                      ),
                    if (!configured && eligible)
                      const Text(
                        'GPS attendance needs an enabled policy and an active workplace for your branch. Contact your administrator.',
                      ),
                    if (pending.isNotEmpty)
                      const Text(
                        'A request is pending review. Resolve or cancel it in My requests before punching again.',
                      ),
                    if (!open && record.status != 'unmarked')
                      const Text(
                        'This day already has attendance. Use a correction request for changes.',
                      ),
                    if (open)
                      const Text(
                        'Check-out belongs to the original check-in day, including overnight work.',
                      ),
                    const SizedBox(height: 16),
                    ListenableBuilder(
                      listenable: _controller,
                      builder: (context, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_controller.error != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                _controller.error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          if (_controller.message != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(_controller.message!),
                            ),
                          if (_controller.retryPending)
                            const Text(
                              'The result could not be confirmed. Retry sends the same captured punch safely.',
                            ),
                          FilledButton.icon(
                            onPressed:
                                _controller.busy ||
                                    (!available && !_controller.retryPending)
                                ? null
                                : () => _punch(open ? 'out' : 'in'),
                            icon: Icon(open ? Icons.logout : Icons.my_location),
                            label: Text(
                              _controller.busy
                                  ? 'Recording...'
                                  : _controller.retryPending
                                  ? 'Retry captured punch'
                                  : open
                                  ? 'Check out'
                                  : 'Check in',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      children: [
                        if (widget.membership.role == AppRole.employee)
                          TextButton(
                            onPressed: () => context.go('/attendance/manual'),
                            child: const Text('Manual attendance'),
                          ),
                        if (employee['id'] != null)
                          OutlinedButton(
                            onPressed: () => context.go(
                              '/attendance/employee/${employee['id']}?date=${record.data['work_date'] ?? settings['company_today']}',
                            ),
                            child: const Text('History and corrections'),
                          ),
                        TextButton(
                          onPressed: () => context.go('/attendance/approvals'),
                          child: const Text('My requests'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}
