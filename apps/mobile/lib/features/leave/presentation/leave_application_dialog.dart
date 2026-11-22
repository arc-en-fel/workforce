import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../../core/widgets/workflow_command_dialog.dart';
import '../../attendance/domain/attendance_models.dart';
import '../domain/leave_repository.dart';

class LeaveApplicationDialog extends StatefulWidget {
  const LeaveApplicationDialog({
    super.key,
    required this.repository,
    required this.company,
    required this.accounts,
    required this.today,
    required this.documentsReady,
  });
  final LeaveRepository repository;
  final String company, today;
  final List<Json> accounts;
  final bool documentsReady;
  @override
  State<LeaveApplicationDialog> createState() => _ApplicationState();
}

class _ApplicationState extends State<LeaveApplicationDialog> {
  final form = GlobalKey<FormState>();
  late final start = TextEditingController(text: widget.today);
  late final end = TextEditingController(text: widget.today);
  final reason = TextEditingController();
  String? account, attachment, fileName, error;
  String part = 'full', key = const Uuid().v4();
  Json? preview;
  bool busy = false;
  @override
  void dispose() {
    start.dispose();
    end.dispose();
    reason.dispose();
    super.dispose();
  }

  Json get values => {
    'p_company_id': widget.company,
    'p_account_id': account,
    'p_start': start.text.trim(),
    'p_end': end.text.trim(),
    'p_day_part': part,
  };
  void changed() => setState(() {
    preview = null;
    key = const Uuid().v4();
  });
  Future<void> calculate() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.repository.preview(values);
      if (mounted) setState(() => preview = result);
    } catch (e) {
      if (mounted) setState(() => error = errorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pick() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await FilePicker.pickFile();
      if (file == null) return;
      final size = await file.length();
      if (size == null || size <= 0 || size > 5 * 1024 * 1024) {
        throw const FormatException('Choose a document smaller than 5 MB.');
      }
      final extension = file.name.split('.').last.toLowerCase();
      final mime = {
        'pdf': 'application/pdf',
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
      }[extension];
      if (mime == null) {
        throw const FormatException('Choose a PDF, JPEG or PNG.');
      }
      final bytes = await file.readAsBytes();
      final id = await widget.repository.upload(
        widget.company,
        file.name,
        mime,
        bytes,
        const Uuid().v4(),
      );
      if (mounted) {
        setState(() {
          attachment = id;
          fileName = file.name;
          key = const Uuid().v4();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException ? e.message : errorMessage(e),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit() async {
    if (busy || preview == null || !form.currentState!.validate()) return;
    final policy = object(preview!['policy']);
    if (policy['document_required'] == true && attachment == null) {
      setState(() => error = 'This policy requires a supporting document.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.command('submit_leave_request', {
        ...values,
        'p_reason': reason.text.trim(),
        'p_attachment_id': attachment,
      }, key);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = errorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: const Text('Apply for leave'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) InlineError(error!),
                DropdownButtonFormField<String>(
                  initialValue: account,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Leave account'),
                  items: widget.accounts
                      .map(
                        (a) => DropdownMenuItem(
                          value: a['id'] as String,
                          child: Text(
                            '${a['name']} | ${a['cycle_start']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: busy
                      ? null
                      : (v) {
                          account = v;
                          changed();
                        },
                  validator: (v) =>
                      v == null ? 'Choose your leave account' : null,
                ),
                const SizedBox(height: 14),
                for (final entry in [(start, 'Start date'), (end, 'End date')])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: TextFormField(
                      controller: entry.$1,
                      enabled: !busy,
                      decoration: InputDecoration(
                        labelText: entry.$2,
                        hintText: 'YYYY-MM-DD',
                      ),
                      onChanged: (_) => changed(),
                      validator: (v) => validIsoDate(v ?? '')
                          ? null
                          : 'Use a valid date, YYYY-MM-DD',
                    ),
                  ),
                DropdownButtonFormField<String>(
                  initialValue: part,
                  decoration: const InputDecoration(labelText: 'Duration'),
                  items: const [
                    DropdownMenuItem(value: 'full', child: Text('Full day(s)')),
                    DropdownMenuItem(value: 'am', child: Text('First half')),
                    DropdownMenuItem(value: 'pm', child: Text('Second half')),
                  ],
                  onChanged: busy
                      ? null
                      : (v) {
                          part = v!;
                          changed();
                        },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: reason,
                  enabled: !busy,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(labelText: 'Reason'),
                  onChanged: (_) {
                    key = const Uuid().v4();
                  },
                  validator: (v) => (v ?? '').trim().length < 5
                      ? 'Enter a reason (at least 5 characters)'
                      : null,
                ),
                if (widget.documentsReady)
                  OutlinedButton.icon(
                    onPressed: busy ? null : pick,
                    icon: const Icon(Icons.attach_file),
                    label: Text(fileName ?? 'Attach PDF or image (up to 5 MB)'),
                  ),
                OutlinedButton(
                  onPressed: busy ? null : calculate,
                  child: const Text('Check duration and balance'),
                ),
                if (preview != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Requested: ${preview!['units']} day(s)\nAvailable: ${object(preview!['balance'])['available']}\nApproval: ${object(preview!['policy'])['approval_route']}',
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: busy || preview == null ? null : submit,
          child: Text(busy ? 'Please wait...' : 'Submit request'),
        ),
      ],
    ),
  );
}
