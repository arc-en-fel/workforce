import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../workspace/domain/models.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';

class AttendanceApprovalsScreen extends StatefulWidget {
  const AttendanceApprovalsScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final AttendanceRepository repository;
  final Membership membership;
  @override
  State<AttendanceApprovalsScreen> createState() =>
      _AttendanceApprovalsScreenState();
}

class _AttendanceApprovalsScreenState extends State<AttendanceApprovalsScreen> {
  late Future<List<Json>> _future;
  String _status = 'pending';
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.requests(widget.membership.companyId, _status);
  }

  void _refresh() => setState(_load);
  Future<void> _decide(Json request, String action) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DecisionDialog(
        repository: widget.repository,
        request: request,
        action: action,
      ),
    );
    if (mounted && changed == true) _refresh();
  }

  @override
  Widget build(BuildContext context) => WorkspacePage(
    children: [
      PageHeader(
        title: widget.membership.role == AppRole.employee
            ? 'My attendance requests'
            : 'Attendance approvals',
        subtitle:
            'Current access and assignment determine which requests you can review.',
        actions: [
          IconButton(
            onPressed: _refresh,
            tooltip: 'Refresh approvals',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      SizedBox(
        width: 220,
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Request status'),
          items: [
            for (final s in ['pending', 'approved', 'rejected', 'cancelled'])
              DropdownMenuItem(
                value: s,
                child: Text(s[0].toUpperCase() + s.substring(1)),
              ),
          ],
          onChanged: (v) => setState(() {
            _status = v!;
            _load();
          }),
        ),
      ),
      const SizedBox(height: 20),
      AsyncContent(
        future: _future,
        onRetry: _refresh,
        builder: (requests) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (requests.isEmpty)
              const MessagePanel(
                icon: Icons.task_alt,
                title: 'No requests',
                message:
                    'Requests matching this status and your access will appear here.',
              ),
            if (requests.length == 200)
              const Text(
                'Showing the oldest 200 requests. Process pending items to see the rest. Use employee history for older decisions.',
              ),
            for (final q in requests)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ContentCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${q['employee_name']} \u00b7 ${q['employee_code']}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${q['work_date']} \u00b7 ${q['timezone']} \u00b7 ${attendanceRequestLabel(q['kind'] as String?)}',
                      ),
                      const SizedBox(height: 12),
                      Text(q['reason'] as String),
                      if (q['admin_only'] == true)
                        const Text('Admin approval required'),
                      if (q['kind'] == 'correction' ||
                          q['kind'] == 'manual_session')
                        Text(
                          'Proposed: ${attendanceLabel(q['proposed_status'] as String)}\n'
                          'In: ${q['proposed_in_local'] ?? 'No time'} \u00b7 Out: ${q['proposed_out_local'] ?? 'No time'}',
                        ),
                      if (q['kind'] == 'location_exception')
                        Text(
                          'Captured ${object(q['gps_event'])['kind']} at ${object(q['gps_event'])['occurred_at']} (UTC)\n'
                          'Distance ${object(q['gps_event'])['distance_m']} m \u00b7 radius ${object(q['gps_event'])['workplace_radius_m']} m \u00b7 accuracy ${object(q['gps_event'])['accuracy_m']} m',
                        ),
                      Text(
                        'Current: ${attendanceLabel(object(q['record'])['status'] as String)} \u00b7 version ${object(q['record'])['row_version']}',
                      ),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          if (_status == 'pending' &&
                              q['can_review'] == true) ...[
                            FilledButton(
                              onPressed: () => _decide(q, 'approve'),
                              child: const Text('Approve'),
                            ),
                            OutlinedButton(
                              onPressed: () => _decide(q, 'reject'),
                              child: const Text('Reject'),
                            ),
                          ],
                          if (_status == 'pending' && q['can_cancel'] == true)
                            TextButton(
                              onPressed: () => _decide(q, 'cancel'),
                              child: const Text('Cancel request'),
                            ),
                          TextButton(
                            onPressed: () => context.go(
                              '/attendance/employee/${q['employee_id']}?date=${q['work_date']}',
                            ),
                            child: const Text('Full details'),
                          ),
                        ],
                      ),
                      if (_status == 'pending' && q['can_review'] != true)
                        const Text(
                          'This request needs another authorized reviewer.',
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({
    required this.repository,
    required this.request,
    required this.action,
  });
  final AttendanceRepository repository;
  final Json request;
  final String action;
  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final _reason = TextEditingController();
  String _key = const Uuid().v4(), _previousReason = '';
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final reason = _reason.text.trim();
    if (widget.action != 'cancel' && reason.length < 3) {
      setState(() => _error = 'Enter a reason of at least 3 characters.');
      return;
    }
    if (reason != _previousReason) {
      _key = const Uuid().v4();
      _previousReason = reason;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.action == 'cancel') {
        await widget.repository.cancel(widget.request['id'] as String, _key);
      } else {
        await widget.repository.decide(
          widget.request['id'] as String,
          widget.action == 'approve',
          reason,
          _key,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(
        '${widget.action[0].toUpperCase()}${widget.action.substring(1)} request',
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.request['employee_name']} \u00b7 ${widget.request['work_date']}\n${widget.request['reason']}',
            ),
            if (widget.action != 'cancel')
              TextField(
                controller: _reason,
                enabled: !_busy,
                maxLength: 500,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Decision reason'),
              ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Back'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Saving...' : 'Confirm'),
        ),
      ],
    ),
  );
}
