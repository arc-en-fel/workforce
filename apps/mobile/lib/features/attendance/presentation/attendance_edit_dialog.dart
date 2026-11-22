import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../../core/errors/app_error.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';

class AttendanceEditDialog extends StatefulWidget {
  const AttendanceEditDialog({
    super.key,
    required this.repository,
    required this.company,
    required this.employee,
    required this.date,
    required this.timezone,
    required this.record,
    required this.correction,
  });
  final AttendanceRepository repository;
  final String company, employee, date, timezone;
  final AttendanceRecord record;
  final bool correction;
  @override
  State<AttendanceEditDialog> createState() => _AttendanceEditDialogState();
}

class _AttendanceEditDialogState extends State<AttendanceEditDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  late final TextEditingController _in, _out;
  late String _status;
  bool _busy = false;
  String? _error, _payload, _key;
  @override
  void initState() {
    super.initState();
    _status = widget.record.status == 'unmarked'
        ? 'present'
        : widget.record.status;
    _in = TextEditingController(text: widget.record.punchIn);
    _out = TextEditingController(text: widget.record.punchOut);
  }

  @override
  void dispose() {
    _reason.dispose();
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final values = <String, dynamic>{
      'p_company_id': widget.company,
      'p_employee_id': widget.employee,
      'p_date': widget.date,
      'p_status': _status,
      'p_reason': _reason.text.trim(),
      'p_expected_version': widget.record.version,
      if (widget.correction) ...{
        'p_in_local': _in.text.trim().isEmpty ? null : _in.text.trim(),
        'p_out_local': _out.text.trim().isEmpty ? null : _out.text.trim(),
      },
    };
    final payload = jsonEncode(values);
    if (_payload != payload) {
      _key = const Uuid().v4();
      _payload = payload;
    }
    values['p_idempotency_key'] = _key;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.correction) {
        await widget.repository.correct(values);
      } else {
        await widget.repository.mark(values);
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
        widget.correction ? 'Request attendance correction' : 'Mark attendance',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${widget.date} \u00b7 ${widget.timezone}'),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _status,
                  decoration: const InputDecoration(
                    labelText: 'Attendance status',
                  ),
                  items: [
                    for (final status in ['present', 'half_day', 'absent'])
                      DropdownMenuItem(
                        value: status,
                        child: Text(attendanceLabel(status)),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _status = value!),
                ),
                if (widget.correction) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Optional times use the company timezone. Enter both, or leave both empty. An authorized reviewer must approve this request.',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _in,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Check-in (YYYY-MM-DD HH:MM)',
                    ),
                    validator: (v) => _validateTime(v),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _out,
                    enabled: !_busy,
                    decoration: const InputDecoration(
                      labelText: 'Check-out (YYYY-MM-DD HH:MM)',
                    ),
                    validator: (v) => _validateTime(v),
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  const Text(
                    'A manual status does not create working hours. Use a correction request to record reviewed times.',
                  ),
                ],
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
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(
            _busy
                ? 'Saving...'
                : widget.correction
                ? 'Submit request'
                : 'Save attendance',
          ),
        ),
      ],
    ),
  );
  String? _validateTime(String? value) {
    if (_in.text.trim().isEmpty != _out.text.trim().isEmpty) {
      return 'Enter both times, or leave both empty.';
    }
    if (_status == 'absent' && (value?.trim().isNotEmpty ?? false)) {
      return 'Absent attendance cannot have punch times.';
    }
    if (value != null &&
        value.trim().isNotEmpty &&
        !RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$').hasMatch(value.trim())) {
      return 'Use YYYY-MM-DD HH:MM.';
    }
    return null;
  }
}
