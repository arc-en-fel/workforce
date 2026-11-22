import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../workspace/domain/models.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';

class AttendanceSettingsScreen extends StatefulWidget {
  const AttendanceSettingsScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final AttendanceRepository repository;
  final Membership membership;
  @override
  State<AttendanceSettingsScreen> createState() =>
      _AttendanceSettingsScreenState();
}

class _AttendanceSettingsScreenState extends State<AttendanceSettingsScreen> {
  late Future<Json> _future;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = widget.repository.settings(widget.membership.companyId);
  }

  void _refresh() => setState(_load);
  @override
  Widget build(BuildContext context) => WorkspacePage(
    children: [
      const PageHeader(
        title: 'Attendance settings',
        subtitle: 'Daily duration targets and branch workplace geofences',
      ),
      if (!widget.membership.isAdmin)
        const Text('Only an administrator can change attendance settings.')
      else
        AsyncContent(
          future: _future,
          onRetry: _refresh,
          builder: (data) => _SettingsForm(
            key: ValueKey(_future),
            data: data,
            repository: widget.repository,
            company: widget.membership.companyId,
            onSaved: _refresh,
          ),
        ),
    ],
  );
}

class _SettingsForm extends StatefulWidget {
  const _SettingsForm({
    super.key,
    required this.data,
    required this.repository,
    required this.company,
    required this.onSaved,
  });
  final Json data;
  final AttendanceRepository repository;
  final String company;
  final VoidCallback onSaved;
  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  final _policyForm = GlobalKey<FormState>(),
      _placeForm = GlobalKey<FormState>();
  late final TextEditingController _target,
      _maximum,
      _accuracy,
      _latitude,
      _longitude,
      _radius;
  late bool _gps, _manual;
  bool _active = true, _busy = false;
  String? _branch, _error, _payload, _key;
  Json _workplace = {};
  @override
  void initState() {
    super.initState();
    final p = object(widget.data['policy']);
    _target = TextEditingController(text: '${p['expected_minutes'] ?? 480}');
    _maximum = TextEditingController(
      text: '${p['max_session_minutes'] ?? 1440}',
    );
    _accuracy = TextEditingController(text: '${p['max_accuracy_m'] ?? 100}');
    _gps = p['gps_enabled'] == true;
    _manual = p['manual_enabled'] == true;
    _latitude = TextEditingController();
    _longitude = TextEditingController();
    _radius = TextEditingController(text: '150');
  }

  @override
  void dispose() {
    for (final c in [
      _target,
      _maximum,
      _accuracy,
      _latitude,
      _longitude,
      _radius,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _selectBranch(String? value) {
    final matches = objects(
      widget.data['workplaces'],
    ).where((w) => w['branch_id'] == value);
    setState(() {
      _branch = value;
      _workplace = matches.isEmpty ? {} : matches.first;
      _latitude.text = '${_workplace['latitude'] ?? ''}';
      _longitude.text = '${_workplace['longitude'] ?? ''}';
      _radius.text = '${_workplace['radius_m'] ?? 150}';
      _active = _workplace['is_active'] != false;
    });
  }

  Future<void> _save(bool policy) async {
    if (_busy ||
        !(policy ? _policyForm : _placeForm).currentState!.validate()) {
      return;
    }
    final Json values = policy
        ? {
            'p_company_id': widget.company,
            'p_expected_minutes': int.parse(_target.text.trim()),
            'p_max_session_minutes': int.parse(_maximum.text.trim()),
            'p_max_accuracy_m': double.parse(_accuracy.text),
            'p_gps_enabled': _gps,
            'p_expected_version':
                object(widget.data['policy'])['row_version'] ?? 0,
          }
        : {
            'p_company_id': widget.company,
            'p_branch_id': _branch,
            'p_latitude': double.parse(_latitude.text),
            'p_longitude': double.parse(_longitude.text),
            'p_radius_m': double.parse(_radius.text),
            'p_is_active': _active,
            'p_expected_version': _workplace['row_version'] ?? 0,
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
      if (policy) {
        await widget.repository.savePolicy(values);
      } else {
        await widget.repository.saveWorkplace(values);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Attendance settings saved.')),
        );
        widget.onSaved();
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveManual() async {
    if (_busy) return;
    final policy = object(widget.data['policy']);
    final payload = jsonEncode({
      'manual': _manual,
      'version': policy['row_version'],
    });
    if (_payload != payload) {
      _key = const Uuid().v4();
      _payload = payload;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.saveManualPolicy(
        widget.company,
        _manual,
        (policy['row_version'] as num).toInt(),
        _key!,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Manual attendance policy saved.')),
        );
        widget.onSaved();
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _number(
    TextEditingController controller,
    String label,
    double min,
    double max, {
    bool integer = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controller,
      enabled: !_busy,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      decoration: InputDecoration(labelText: label),
      validator: (value) {
        final n = double.tryParse(value?.trim() ?? '');
        if (n == null ||
            !n.isFinite ||
            n < min ||
            n > max ||
            (integer && int.tryParse(value?.trim() ?? '') == null)) {
          return 'Enter ${integer ? 'a whole number' : 'a number'} from $min to $max.';
        }
        return null;
      },
    ),
  );
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ContentCard(
        child: Form(
          key: _policyForm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Attendance policy',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                widget.data['policy'] == null
                    ? 'Not configured. These are suggested values for your first save.'
                    : 'Saved company policy',
              ),
              const Text(
                'Targets are attendance durations only. They do not calculate pay or define a roster. Existing days retain their original duration policy.',
              ),
              const SizedBox(height: 16),
              _number(
                _target,
                'Expected working minutes per day',
                1,
                1440,
                integer: true,
              ),
              _number(
                _maximum,
                'Maximum session minutes (including overnight)',
                1,
                2160,
                integer: true,
              ),
              _number(
                _accuracy,
                'Maximum accepted location accuracy (metres)',
                5,
                500,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enable GPS attendance'),
                subtitle: const Text(
                  'Each employee also needs an active workplace for their branch.',
                ),
                value: _gps,
                onChanged: _busy ? null : (v) => setState(() => _gps = v),
              ),
              FilledButton(
                onPressed: _busy ? null : () => _save(true),
                child: const Text('Save policy'),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      ContentCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Manual attendance',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (object(
              widget.data['policy'],
            ).containsKey('manual_enabled')) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow manual punch requests'),
                subtitle: const Text(
                  'An Admin must approve completed manual sessions. Disabling this stops new check-ins; open sessions can still finish for review.',
                ),
                value: _manual,
                onChanged: _busy ? null : (v) => setState(() => _manual = v),
              ),
              FilledButton(
                onPressed: _busy ? null : _saveManual,
                child: const Text('Save manual policy'),
              ),
            ] else
              Text(
                widget.data['policy'] == null
                    ? 'Save the company attendance policy first.'
                    : 'Manual punch requests are not enabled for this workspace yet.',
              ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      ContentCard(
        child: Form(
          key: _placeForm,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Branch workplace',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Text(
                'Enter the actual workplace coordinates. Outside-geofence punches require authorized review.',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _branch,
                decoration: const InputDecoration(labelText: 'Branch'),
                items: [
                  for (final b in objects(
                    widget.data['branches'],
                  ).where((b) => b['is_active'] == true))
                    DropdownMenuItem(
                      value: b['id'] as String,
                      child: Text(b['name'] as String),
                    ),
                ],
                onChanged: _busy ? null : _selectBranch,
                validator: (v) => v == null ? 'Select an active branch.' : null,
              ),
              const SizedBox(height: 16),
              _number(_latitude, 'Workplace latitude', -90, 90),
              _number(_longitude, 'Workplace longitude', -180, 180),
              _number(_radius, 'Geofence radius (metres)', 20, 10000),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Workplace active'),
                value: _active,
                onChanged: _busy ? null : (v) => setState(() => _active = v),
              ),
              FilledButton(
                onPressed: _busy ? null : () => _save(false),
                child: const Text('Save workplace'),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
