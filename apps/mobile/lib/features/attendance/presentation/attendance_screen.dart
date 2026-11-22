import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../workspace/domain/models.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';
import 'attendance_widgets.dart';
import 'employee_attendance_summary.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final AttendanceRepository repository;
  final Membership membership;
  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  late Future<(AttendanceDay, Json)> _future;
  final _search = TextEditingController();
  Timer? _debounce;
  Future<Json>? _self;
  String? _date, _branch;
  String _status = 'all';
  int _offset = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Json> _loadSelf() async {
    final data = await widget.repository.self(widget.membership.companyId);
    final record = object(data['record']), employee = object(data['employee']);
    if (record['id'] != null && employee['id'] != null) {
      final detail = await widget.repository.detail(
        widget.membership.companyId,
        employee['id'] as String,
        record['work_date'] as String,
      );
      final requests = objects(detail['requests']);
      data['last_request'] = requests.isEmpty ? null : requests.first;
      data['attendance_method'] = objects(detail['gps_events']).isNotEmpty
          ? 'GPS'
          : objects(detail['manual_sessions']).isNotEmpty
          ? 'Manual request'
          : 'Admin marking / reviewed correction';
    }
    return data;
  }

  void _load() {
    if (widget.membership.role == AppRole.employee) _self = _loadSelf();
    final day = widget.repository.day(
      widget.membership.companyId,
      date: _date,
      search: _search.text.trim(),
      branch: _branch,
      status: _status,
      offset: _offset,
    );
    final settings = widget.repository.settings(widget.membership.companyId);
    _future = Future.wait([
      day,
      settings,
    ]).then((values) => (values[0] as AttendanceDay, values[1] as Json));
  }

  void _refresh() => setState(_load);
  void _filter(VoidCallback change) {
    setState(() {
      change();
      _offset = 0;
      _load();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WorkspacePage(
    children: [
      PageHeader(
        title: widget.membership.role == AppRole.employee
            ? 'My attendance'
            : 'Attendance',
        subtitle:
            'Company-local days \u00b7 ${widget.membership.companyTimezone}',
        actions: [
          if (widget.membership.role == AppRole.employee)
            FilledButton(
              onPressed: () => context.go('/attendance/manual'),
              child: const Text('Manual Check In / Out'),
            ),
          OutlinedButton.icon(
            onPressed: () => context.go('/attendance/approvals'),
            icon: const Icon(Icons.fact_check_outlined),
            label: Text(
              widget.membership.role == AppRole.employee
                  ? 'My requests'
                  : 'Approvals',
            ),
          ),
          IconButton(
            onPressed: _refresh,
            tooltip: 'Refresh attendance',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      if (_self != null) ...[
        AsyncContent(
          future: _self!,
          onRetry: _refresh,
          builder: (data) => EmployeeAttendanceSummary(data: data),
        ),
        const SizedBox(height: 20),
        Text(
          'Attendance history',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
      ],
      if (widget.membership.role != AppRole.employee)
        ContentCard(
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(
              labelText: 'Search employee name or ID',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), () {
                if (mounted) _filter(() {});
              });
            },
          ),
        ),
      const SizedBox(height: 16),
      AsyncContent(
        future: _future,
        onRetry: _refresh,
        builder: (result) {
          final data = result.$1, settings = result.$2;
          final today = DateTime.parse(settings['company_today'] as String);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final selected = await showDatePicker(
                        context: context,
                        initialDate: DateTime.parse(data.date),
                        firstDate: DateTime(2000),
                        lastDate: today,
                      );
                      if (selected != null && mounted) {
                        _filter(() => _date = dateOnly(selected));
                      }
                    },
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(data.date),
                  ),
                  SizedBox(
                    width: 200,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _branch ?? '',

                      decoration: const InputDecoration(labelText: 'Branch'),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('All branches'),
                        ),
                        for (final b in objects(settings['branches']))
                          DropdownMenuItem(
                            value: b['id'] as String,
                            child: Text(b['name'] as String),
                          ),
                      ],
                      onChanged: (v) =>
                          _filter(() => _branch = v == '' ? null : v),
                    ),
                  ),
                  SizedBox(
                    width: 180,
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _status,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: [
                        const DropdownMenuItem(
                          value: 'all',
                          child: Text('All statuses'),
                        ),
                        for (final s in [
                          'unmarked',
                          'present',
                          'half_day',
                          'absent',
                        ])
                          DropdownMenuItem(
                            value: s,
                            child: Text(attendanceLabel(s)),
                          ),
                      ],
                      onChanged: (v) => _filter(() => _status = v!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              AttendanceMetrics(summary: data.summary),
              const SizedBox(height: 12),
              const Text(
                'Counts follow the date, branch and search. Unmarked days are not counted as absent. Leave is not enabled.',
              ),
              const SizedBox(height: 20),
              if (data.items.isEmpty)
                const MessagePanel(
                  icon: Icons.event_available_outlined,
                  title: 'No employees match',
                  message:
                      'Try another date, branch or search. Only employees within your access appear.',
                )
              else ...[
                for (final row in data.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ContentCard(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        isThreeLine: true,
                        contentPadding: const EdgeInsets.all(16),
                        title: Text(
                          row['full_name'] as String,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${row['employee_code']} \u00b7 ${row['branch_name'] ?? 'No branch'}',
                            ),
                            Text(
                              'In: ${object(row['record'])['punch_in_local'] ?? '-'}\nOut: ${object(row['record'])['punch_out_local'] ?? '-'}',
                            ),
                            Text(
                              'Worked: ${minutesLabel(object(row['record'])['worked_minutes'] as num?)}',
                            ),
                            AttendanceBadge(row['attendance_status'] as String),
                          ],
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.go(
                          '/attendance/employee/${row['id']}?date=${data.date}',
                        ),
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${_offset + 1}-${_offset + data.items.length} of ${data.total}',
                    ),
                    TextButton(
                      onPressed: _offset == 0
                          ? null
                          : () {
                              setState(() {
                                _offset -= 50;
                                _load();
                              });
                            },
                      child: const Text('Previous'),
                    ),
                    TextButton(
                      onPressed: _offset + data.items.length >= data.total
                          ? null
                          : () {
                              setState(() {
                                _offset += 50;
                                _load();
                              });
                            },
                      child: const Text('Next'),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    ],
  );
}
