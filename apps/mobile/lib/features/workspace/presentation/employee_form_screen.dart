import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/validation/validators.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../domain/models.dart';
import '../domain/workforce_repository.dart';

class EmployeeFormScreen extends StatefulWidget {
  const EmployeeFormScreen({
    super.key,
    required this.repository,
    required this.membership,
    this.employeeId,
  });
  final WorkforceRepository repository;
  final Membership membership;
  final String? employeeId;
  @override
  State<EmployeeFormScreen> createState() => _EmployeeFormScreenState();
}

class _EmployeeFormScreenState extends State<EmployeeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _title = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _hire = TextEditingController();
  final _commandKey = OperationKey();
  Future<_FormData>? _future;
  DateTime _hireDate = DateUtils.dateOnly(DateTime.now());
  String _employmentType = 'regular';
  String? _branchId, _managerId, _error;
  Employee? _employee;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.membership.isAdmin) _future = _load();
  }

  Future<_FormData> _load() async {
    final results = await Future.wait<Object>([
      widget.repository.branches(widget.membership.companyId),
      widget.repository.managers(widget.membership.companyId),
      if (widget.employeeId != null)
        widget.repository.employee(widget.employeeId!),
    ]);
    final employee = widget.employeeId == null ? null : results[2] as Employee;
    if (!mounted) {
      return _FormData(
        results[0] as List<Branch>,
        results[1] as List<ManagerOption>,
      );
    }
    _employee = employee;
    _name.text = employee?.fullName ?? '';
    _code.text = employee?.employeeCode ?? '';
    _title.text = employee?.jobTitle ?? '';
    _email.text = employee?.email ?? '';
    _phone.text = employee?.phone ?? '';
    _hireDate = employee?.hireDate ?? DateUtils.dateOnly(DateTime.now());
    _hire.text = DateFormat.yMMMd().format(_hireDate);
    _employmentType = employee?.employmentType ?? 'regular';
    _branchId = employee?.branchId;
    _managerId = employee?.managerMembershipId;
    _error = null;
    return _FormData(
      results[0] as List<Branch>,
      results[1] as List<ManagerOption>,
    );
  }

  void _reload() => setState(() {
    _future = _load();
  });
  @override
  void dispose() {
    for (final controller in [_name, _code, _title, _email, _phone, _hire]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _chooseHireDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _hireDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(DateTime.now().year + 10),
    );
    if (date != null && mounted) {
      setState(() {
        _hireDate = date;
        _hire.text = DateFormat.yMMMd().format(date);
      });
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final payload = <String, dynamic>{
      if (_employee != null) 'id': _employee!.id,
      if (_employee != null) 'row_version': _employee!.rowVersion,
      'employee_code': _code.text.trim().toUpperCase(),
      'full_name': _name.text.trim(),
      'job_title': _title.text.trim().isEmpty ? null : _title.text.trim(),
      'employment_type': _employmentType,
      'hire_date': DateFormat('yyyy-MM-dd').format(_hireDate),
      'branch_id': _branchId,
      'manager_membership_id': _managerId,
      'email': _email.text.trim().isEmpty
          ? null
          : _email.text.trim().toLowerCase(),
      'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.repository.saveEmployee(
        widget.membership.companyId,
        payload,
        _commandKey.forPayload(payload),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _employee == null
                ? 'Employee record created.'
                : 'Employee details saved.',
          ),
        ),
      );
      context.go('/employees/${saved.id}');
    } catch (error) {
      if (mounted) setState(() => _error = errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _cancel() => context.go(
    widget.employeeId == null
        ? '/employees'
        : '/employees/${widget.employeeId}',
  );
  @override
  Widget build(BuildContext context) {
    if (!widget.membership.isAdmin) return const AccessDeniedPanel();
    return WorkspacePage(
      maxWidth: 900,
      children: [
        PageHeader(
          title: widget.employeeId == null
              ? 'Add an employee'
              : 'Edit employee',
          subtitle: 'Keep employment details and reporting lines up to date.',
          actions: [
            TextButton.icon(
              onPressed: _saving ? null : _cancel,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back'),
            ),
          ],
        ),
        AsyncContent(
          future: _future!,
          onRetry: _reload,
          builder: (data) {
            if (_employee != null && !_employee!.isActive) {
              return const MessagePanel(
                icon: Icons.person_off_outlined,
                title: 'Employee is inactive',
                message:
                    'This employee record is retained for history and cannot be edited.',
              );
            }
            final branches = data.branches
                .where((item) => item.isActive || item.id == _branchId)
                .toList();
            final managers = data.managers
                .where((item) => item.id != _employee?.membershipId)
                .toList();
            final managerValue = managers.any((item) => item.id == _managerId)
                ? _managerId
                : null;
            return ContentCard(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ...[
                      InlineError(_error!),
                      if (_employee != null)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _saving ? null : _reload,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Reload current record'),
                          ),
                        ),
                    ],
                    Text(
                      'Work details',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _FieldGrid(
                      children: [
                        TextFormField(
                          controller: _name,
                          enabled: !_saving,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Full name *',
                          ),
                          validator: (value) => Validators.requiredText(
                            value,
                            label: 'Name',
                            min: 2,
                          ),
                        ),
                        TextFormField(
                          controller: _code,
                          enabled: !_saving,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Employee code *',
                            hintText: 'EMP001',
                          ),
                          validator: Validators.code,
                        ),
                        TextFormField(
                          controller: _title,
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            labelText: 'Job title',
                          ),
                          maxLength: 120,
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: _employmentType,
                          decoration: const InputDecoration(
                            labelText: 'Employment type *',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'regular',
                              child: Text('Regular'),
                            ),
                            DropdownMenuItem(
                              value: 'contract',
                              child: Text('Contract'),
                            ),
                            DropdownMenuItem(
                              value: 'temporary',
                              child: Text('Temporary'),
                            ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) {
                                  if (value != null) {
                                    setState(() => _employmentType = value);
                                  }
                                },
                        ),
                        TextFormField(
                          controller: _hire,
                          readOnly: true,
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            labelText: 'Joining date *',
                            suffixIcon: Icon(Icons.calendar_today_outlined),
                          ),
                          onTap: _chooseHireDate,
                        ),
                      ],
                    ),
                    const Divider(height: 48),
                    Text(
                      'Assignments',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Choose a branch and the manager responsible for this employee.',
                    ),
                    const SizedBox(height: 24),
                    _FieldGrid(
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: _branchId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Branch',
                          ),
                          items: [
                            const DropdownMenuItem<String>(
                              value: null,
                              child: Text('Not assigned'),
                            ),
                            ...branches.map(
                              (branch) => DropdownMenuItem(
                                value: branch.id,
                                child: Text(
                                  '${branch.name}${branch.isActive ? '' : ' (inactive)'}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) => setState(() => _branchId = value),
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: managerValue,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Manager',
                          ),
                          items: [
                            const DropdownMenuItem<String>(
                              value: null,
                              child: Text('Not assigned'),
                            ),
                            ...managers.map(
                              (manager) => DropdownMenuItem(
                                value: manager.id,
                                child: Text(
                                  manager.displayName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) => setState(() => _managerId = value),
                        ),
                      ],
                    ),
                    if (branches.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          'No branches are available. You can add one from Branches.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    const Divider(height: 48),
                    Text(
                      'Private contact details',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Visible to administrators and the employee. Saving this form creates an HR record; app access is invited separately.',
                    ),
                    const SizedBox(height: 24),
                    _FieldGrid(
                      children: [
                        TextFormField(
                          controller: _email,
                          enabled: !_saving,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Email address',
                          ),
                          validator: (value) =>
                              Validators.email(value, required: false),
                        ),
                        TextFormField(
                          controller: _phone,
                          enabled: !_saving,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone number',
                          ),
                          validator: Validators.phone,
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        OutlinedButton(
                          onPressed: _saving ? null : _cancel,
                          child: const Text('Cancel'),
                        ),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.check),
                          label: Text(
                            _saving
                                ? 'Saving…'
                                : widget.employeeId == null
                                ? 'Create employee'
                                : 'Save changes',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _FormData {
  const _FormData(this.branches, this.managers);
  final List<Branch> branches;
  final List<ManagerOption> managers;
}

class _FieldGrid extends StatelessWidget {
  const _FieldGrid({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth < 600
          ? constraints.maxWidth
          : (constraints.maxWidth - 20) / 2;
      return Wrap(
        spacing: 20,
        runSpacing: 20,
        children: children
            .map((child) => SizedBox(width: width, child: child))
            .toList(),
      );
    },
  );
}
