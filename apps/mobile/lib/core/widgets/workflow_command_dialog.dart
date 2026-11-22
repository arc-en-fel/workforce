import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'workspace_widgets.dart';
import '../errors/app_error.dart';
import '../../features/attendance/domain/attendance_models.dart';

class WorkflowField {
  const WorkflowField(
    this.name,
    this.label, {
    this.initial = '',
    this.options,
    this.toggle = false,
    this.required = true,
    this.number = false,
    this.integer = false,
    this.date = false,
    this.lines = 1,
  });
  final String name, label;
  final Object? initial;
  final Map<String, String>? options;
  final bool toggle, required, number, integer, date;
  final int lines;
}

bool validIsoDate(String value) {
  final parsed = DateTime.tryParse(value);
  return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) &&
      parsed != null &&
      parsed.toIso8601String().substring(0, 10) == value;
}

Future<bool> workflowDialog(
  BuildContext context, {
  required String title,
  required List<WorkflowField> fields,
  required Future<void> Function(Json, String) submit,
  String? description,
  String action = 'Save',
}) async =>
    await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => _CommandDialog(
        title: title,
        fields: fields,
        submit: submit,
        description: description,
        action: action,
      ),
    ) ??
    false;

class _CommandDialog extends StatefulWidget {
  const _CommandDialog({
    required this.title,
    required this.fields,
    required this.submit,
    this.description,
    required this.action,
  });
  final String title, action;
  final String? description;
  final List<WorkflowField> fields;
  final Future<void> Function(Json, String) submit;
  @override
  State<_CommandDialog> createState() => _CommandState();
}

class _CommandState extends State<_CommandDialog> {
  final form = GlobalKey<FormState>();
  final values = <String, dynamic>{};
  bool busy = false;
  String? error;
  String key = const Uuid().v4();
  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      values[f.name] = f.toggle
          ? f.initial == true
          : f.initial?.toString() ?? '';
    }
  }

  void changed(String name, dynamic value) {
    values[name] = value;
    key = const Uuid().v4();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() || busy) return;
    final data = <String, dynamic>{};
    for (final f in widget.fields) {
      final v = values[f.name];
      data[f.name] = f.toggle
          ? v
          : (v.toString().trim().isEmpty && !f.required
                ? null
                : f.integer
                ? int.parse(v.toString())
                : v.toString().trim());
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.submit(data, key);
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
      title: Text(widget.title),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.description != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(widget.description!),
                  ),
                if (error != null) InlineError(error!),
                for (final f in widget.fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: f.toggle
                        ? SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(f.label),
                            value: values[f.name] == true,
                            onChanged: busy
                                ? null
                                : (v) => setState(() => changed(f.name, v)),
                          )
                        : f.options != null
                        ? DropdownButtonFormField<String>(
                            initialValue: f.options!.containsKey(values[f.name])
                                ? values[f.name] as String
                                : null,
                            isExpanded: true,
                            decoration: InputDecoration(labelText: f.label),
                            items: f.options!.entries
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e.key,
                                    child: Text(
                                      e.value,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: busy ? null : (v) => changed(f.name, v),
                            validator: (v) => f.required && v == null
                                ? 'Choose an option'
                                : null,
                          )
                        : TextFormField(
                            initialValue: values[f.name].toString(),
                            enabled: !busy,
                            maxLines: f.lines,
                            decoration: InputDecoration(
                              labelText: f.label,
                              hintText: f.date ? 'YYYY-MM-DD' : null,
                            ),
                            keyboardType: f.number || f.integer
                                ? const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  )
                                : TextInputType.text,
                            onChanged: (v) => changed(f.name, v),
                            validator: (v) {
                              final t = (v ?? '').trim();
                              if (t.isEmpty) {
                                return f.required ? 'Required' : null;
                              }
                              if (f.date && !validIsoDate(t)) {
                                return 'Enter a valid date as YYYY-MM-DD';
                              }
                              if (f.integer && int.tryParse(t) == null) {
                                return 'Enter a whole number';
                              }
                              if (f.number &&
                                  !RegExp(r'^-?\d+(\.\d{1,4})?$').hasMatch(t)) {
                                return 'Enter a decimal amount (up to four places)';
                              }
                              return null;
                            },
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
          onPressed: busy ? null : save,
          child: Text(busy ? 'Saving...' : widget.action),
        ),
      ],
    ),
  );
}
