import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../workspace/domain/models.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';
import 'attendance_widgets.dart';

class ManualAttendanceScreen extends StatefulWidget {
  const ManualAttendanceScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final AttendanceRepository repository;
  final Membership membership;
  @override
  State<ManualAttendanceScreen> createState() => _ManualAttendanceScreenState();
}

class _ManualAttendanceScreenState extends State<ManualAttendanceScreen> {
  late Future<Json> _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.self(widget.membership.companyId);
  }

  void _refresh() => setState(_load);
  Future<void> _request(String kind) async {
    final saved = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => _ManualPunchDialog(
        repository: widget.repository,
        company: widget.membership.companyId,
        kind: kind,
      ),
    );
    if (mounted && saved == true) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.membership.role != AppRole.employee) {
      return const AccessDeniedPanel();
    }
    return WorkspacePage(
      children: [
        PageHeader(
          title: 'Manual attendance',
          subtitle: 'Check in and out for Admin review',
          actions: [
            IconButton(
              onPressed: _refresh,
              tooltip: 'Refresh manual attendance',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const ContentCard(
          child: Text(
            'Manual punches use the time received by the server. After check-out, an Admin must approve the request before it counts as attendance. No GPS verification is claimed.',
          ),
        ),
        const SizedBox(height: 20),
        AsyncContent(
          future: _future,
          onRetry: _refresh,
          builder: (data) {
            final employee = object(data['employee']),
                settings = object(data['settings']),
                manual = object(data['manual_session']);
            final record = AttendanceRecord(object(data['record']));
            final open = manual.isNotEmpty && manual['closed_at'] == null;
            final pending = objects(data['pending']).isNotEmpty;
            final eligible = data['eligible'] == true;
            final manualAvailable = data.containsKey('manual_session');
            final policyEnabled =
                object(settings['policy'])['manual_enabled'] == true;
            final manualEnabled = manualAvailable && (policyEnabled || open);
            final gpsOpen = data['open_session'] == true;
            final canPunch =
                manualEnabled &&
                eligible &&
                !record.locked &&
                !pending &&
                !gpsOpen &&
                (open || (manual.isEmpty && record.status == 'unmarked'));
            return ContentCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    employee['full_name'] as String? ??
                        'No linked employee profile',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    '${record.data['work_date'] ?? settings['company_today']} \u00b7 ${settings['timezone']}',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    open
                        ? 'Check-in captured; waiting for check-out'
                        : manual['request_status'] == 'pending'
                        ? 'Pending Admin approval'
                        : manual['request_status'] != null
                        ? 'Request ${manual['request_status']}'
                        : manual.isNotEmpty
                        ? 'Manual check-in cancelled or resolved by correction'
                        : 'No manual punches for this day',
                  ),
                  DetailField(
                    label: 'Captured manual check-in',
                    value:
                        manual['punch_in_local'] as String? ?? 'Not recorded',
                  ),
                  DetailField(
                    label: 'Captured manual check-out',
                    value:
                        manual['punch_out_local'] as String? ?? 'Not recorded',
                  ),
                  const Text('Effective attendance'),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AttendanceBadge(record.status),
                  ),
                  if (!manualAvailable)
                    const Text(
                      'Manual punch requests are not enabled for this workspace yet. Use GPS attendance or request a correction.',
                    ),
                  if (manualAvailable && !policyEnabled)
                    Text(
                      open
                          ? 'Manual check-in is now disabled. You can finish this existing session for Admin review.'
                          : 'Company policy does not allow manual check-in. Contact your administrator or use GPS attendance.',
                    ),
                  if (!eligible)
                    const Text(
                      'An active linked employee profile is required.',
                    ),
                  if (record.locked)
                    const Text('This attendance day is locked.'),
                  if (pending)
                    const Text(
                      'Resolve or cancel the pending request in My requests before making another change.',
                    ),
                  if (gpsOpen)
                    const Text(
                      'A GPS session is open. Check out using Geo attendance.',
                    ),
                  if (!open &&
                      !pending &&
                      (manual.isNotEmpty || record.status != 'unmarked'))
                    const Text(
                      'This day already has attendance or a manual attempt. Use History and corrections for changes.',
                    ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: canPunch
                        ? () => _request(open ? 'out' : 'in')
                        : null,
                    icon: Icon(open ? Icons.logout : Icons.login),
                    label: Text(open ? 'Manual Check Out' : 'Manual Check In'),
                  ),
                  if (open)
                    TextButton(
                      onPressed: canPunch ? () => _request('cancel') : null,
                      child: const Text('Cancel manual check-in'),
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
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
                      TextButton(
                        onPressed: () => context.go('/geo'),
                        child: const Text('Geo attendance'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ManualPunchDialog extends StatefulWidget {
  const _ManualPunchDialog({
    required this.repository,
    required this.company,
    required this.kind,
  });
  final AttendanceRepository repository;
  final String company, kind;
  @override
  State<_ManualPunchDialog> createState() => _ManualPunchDialogState();
}

class _ManualPunchDialogState extends State<_ManualPunchDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  String? _key, _previousReason, _error;
  bool _busy = false;
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final reason = _reason.text.trim();
    if (reason != _previousReason) {
      _key = const Uuid().v4();
      _previousReason = reason;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.kind == 'cancel') {
        await widget.repository.cancelManual(widget.company, reason, _key!);
      } else {
        await widget.repository.manualPunch(
          widget.company,
          widget.kind,
          reason,
          _key!,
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
        widget.kind == 'cancel'
            ? 'Cancel manual check-in'
            : widget.kind == 'in'
            ? 'Manual Check In'
            : 'Manual Check Out',
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.kind == 'cancel'
                      ? 'The original check-in remains in history. Attendance will not be marked.'
                      : widget.kind == 'in'
                      ? 'Capture check-in now. After you check out, your request needs Admin approval.'
                      : 'Capture check-out now and send both times to an Admin for approval.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _reason,
                  enabled: !_busy,
                  maxLength: 500,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Reason'),
                  validator: (v) => (v?.trim().length ?? 0) < 5
                      ? 'Enter at least 5 characters.'
                      : null,
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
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
