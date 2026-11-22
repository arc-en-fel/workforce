import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../workspace/domain/models.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';
import 'attendance_widgets.dart';
import 'attendance_edit_dialog.dart';

class AttendanceDetailScreen extends StatefulWidget {
  const AttendanceDetailScreen({
    super.key,
    required this.repository,
    required this.membership,
    required this.employee,
    this.date,
  });
  final AttendanceRepository repository;
  final Membership membership;
  final String employee;
  final String? date;
  @override
  State<AttendanceDetailScreen> createState() => _AttendanceDetailScreenState();
}

class _AttendanceDetailScreenState extends State<AttendanceDetailScreen> {
  late Future<(Json, Json, Json)> _future;
  String? _date;
  @override
  void initState() {
    super.initState();
    _date = widget.date;
    _load();
  }

  void _load() {
    _future = _fetch();
  }

  Future<(Json, Json, Json)> _fetch() async {
    final settings = await widget.repository.settings(
      widget.membership.companyId,
    );
    final date = _date ?? settings['company_today'] as String;
    final values = await Future.wait([
      widget.repository.detail(
        widget.membership.companyId,
        widget.employee,
        date,
      ),
      widget.repository.history(
        widget.membership.companyId,
        widget.employee,
        calendarDaysBefore(date, 29),
        date,
      ),
    ]);
    return (values[0], values[1], settings);
  }

  void _refresh() => setState(_load);
  Future<void> _edit(Json detail, bool correction) async {
    final record = AttendanceRecord(object(detail['record']));
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AttendanceEditDialog(
        repository: widget.repository,
        company: widget.membership.companyId,
        employee: widget.employee,
        date: detail['date'] as String,
        timezone:
            record.data['timezone'] as String? ??
            widget.membership.companyTimezone,
        record: record,
        correction: correction,
      ),
    );
    if (saved == true && mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) => WorkspacePage(
    children: [
      PageHeader(
        title: 'Attendance details',
        subtitle: 'History, original punches and reviewed corrections',
        actions: [
          TextButton(
            onPressed: () => context.go('/attendance'),
            child: const Text('Attendance list'),
          ),
          IconButton(
            onPressed: _refresh,
            tooltip: 'Refresh details',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      AsyncContent(
        future: _future,
        onRetry: _refresh,
        builder: (result) {
          final detail = result.$1, history = result.$2, settings = result.$3;
          final employee = object(detail['employee']),
              record = AttendanceRecord(object(detail['record']));
          final pending = objects(
            detail['requests'],
          ).any((r) => r['status'] == 'pending');
          final selectedDate = DateTime.parse(detail['date'] as String);
          final today = DateTime.parse(settings['company_today'] as String);
          final hireDate = DateTime.parse(employee['hire_date'] as String);
          final endDate = employee['end_date'] == null
              ? null
              : DateTime.parse(employee['end_date'] as String);
          final firstDate = hireDate.isAfter(today) ? today : hireDate;
          final pickerDate = selectedDate.isAfter(today)
              ? today
              : selectedDate.isBefore(firstDate)
              ? firstDate
              : selectedDate;
          final eligibleDate =
              !selectedDate.isBefore(hireDate) &&
              !selectedDate.isAfter(today) &&
              (endDate == null || !selectedDate.isAfter(endDate));
          final canChange = !record.locked && !pending && eligibleDate;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (object(detail['effective'])['leave_sources'] is List &&
                  objects(
                    object(detail['effective'])['leave_sources'],
                  ).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: ContentCard(
                    child: Text(
                      'Effective day: ${object(detail['effective'])['effective_status']}\nPaid leave ${object(detail['effective'])['paid_leave_units']} | Unpaid leave ${object(detail['effective'])['unpaid_leave_units']}\nOriginal attendance evidence is shown below.',
                    ),
                  ),
                ),
              ContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      employee['full_name'] as String,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    Text(
                      '${employee['employee_code']} \u00b7 ${employee['branch_name'] ?? 'No branch'}',
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: pickerDate,
                          firstDate: firstDate,
                          lastDate: today,
                        );
                        if (picked != null && mounted) {
                          setState(() {
                            _date = dateOnly(picked);
                            _load();
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(detail['date'] as String),
                    ),
                    AttendanceBadge(record.status),
                    DetailField(
                      label: 'Check-in (${widget.membership.companyTimezone})',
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
                    if (record.id != null)
                      DetailField(
                        label: 'Last modification (UTC)',
                        value:
                            '${record.data['updated_at']} \u00b7 actor ${record.data['updated_by']}',
                      ),
                    if (!eligibleDate)
                      const Text(
                        'Attendance changes are available only for employment dates up to today.',
                      ),
                    if (record.locked)
                      const Text(
                        'This day is locked. Changes are unavailable.',
                      ),
                    if (pending)
                      const Text(
                        'A request is awaiting review. Resolve or cancel it before making another change.',
                      ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        if (widget.membership.isAdmin &&
                            objects(detail['sessions']).isEmpty &&
                            objects(detail['manual_sessions']).isEmpty)
                          FilledButton(
                            onPressed: canChange
                                ? () => _edit(detail, false)
                                : null,
                            child: const Text('Mark attendance'),
                          ),
                        OutlinedButton(
                          onPressed: canChange
                              ? () => _edit(detail, true)
                              : null,
                          child: const Text('Request correction'),
                        ),
                        TextButton(
                          onPressed: () => context.go('/attendance/approvals'),
                          child: const Text('Requests and approvals'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (objects(detail['manual_sessions']).isNotEmpty) ...[
                const SizedBox(height: 20),
                ContentCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Original manual punches',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Text(
                        'Server receipt times in UTC. These punches require Admin approval and have no GPS evidence.',
                      ),
                      for (final m in objects(detail['manual_sessions']))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('In: ${m['punch_in_at']}'),
                          subtitle: Text(
                            'Out: ${m['punch_out_at'] ?? 'Not recorded'}\n${m['reason']}',
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              ContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Original location evidence',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Text(
                      'GPS coordinates support attendance review; they do not prove identity. Times below are UTC.',
                    ),
                    if (objects(detail['gps_events']).isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text('No GPS evidence recorded.'),
                      ),
                    for (final e in objects(detail['gps_events']))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${e['kind'] == 'in' ? 'Check-in' : 'Check-out'} \u00b7 ${e['occurred_at']}',
                        ),
                        subtitle: Text(
                          '${e['latitude']}, ${e['longitude']} \u00b7 accuracy ${e['accuracy_m']} m\n'
                          'Distance ${e['distance_m']} m \u00b7 radius ${e['workplace_radius_m']} m\n${e['exception_reason'] ?? 'Within configured policy'}',
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              ContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Requests and decisions',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (objects(detail['requests']).isEmpty)
                      const Text('No requests for this day.'),
                    for (final q in objects(detail['requests']))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${attendanceRequestLabel(q['kind'] as String?)} \u00b7 ${q['status']}',
                        ),
                        subtitle: Text(
                          '${q['reason']}\nSubmitted ${q['created_at']} (UTC) by ${q['submitted_by']}'
                          '${q['approval'] == null ? '' : '\nDecision: ${object(q['approval'])['reason']} \u00b7 ${object(q['approval'])['created_at']} (UTC) \u00b7 ${object(q['approval'])['decided_by']}'}',
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              ContentCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '30-day history ending ${detail['date']}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Text(
                      'Select an earlier date above to browse older history.',
                    ),
                    for (final day in objects(history['items']))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(day['date'] as String),
                        subtitle: Text(
                          minutesLabel(
                            object(day['record'])['worked_minutes'] as num?,
                          ),
                        ),
                        trailing: AttendanceBadge(
                          object(day['record'])['status'] as String? ??
                              'unmarked',
                        ),
                        onTap: () => setState(() {
                          _date = day['date'] as String;
                          _load();
                        }),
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
