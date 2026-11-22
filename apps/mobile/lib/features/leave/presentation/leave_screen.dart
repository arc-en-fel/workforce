import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../../core/widgets/workflow_command_dialog.dart';
import '../../../core/errors/app_error.dart';
import '../../attendance/domain/attendance_models.dart';
import '../../workspace/domain/models.dart';
import '../domain/leave_repository.dart';
import 'leave_application_dialog.dart';

class LeaveScreen extends StatefulWidget {
  const LeaveScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final LeaveRepository repository;
  final Membership membership;
  @override
  State<LeaveScreen> createState() => _LeaveState();
}

class _LeaveState extends State<LeaveScreen> {
  late Future<Json> future;
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  String status = 'all';
  String? employee;
  String iso(DateTime d) => d.toIso8601String().substring(0, 10);
  String get company => widget.membership.companyId;
  @override
  void initState() {
    super.initState();
    reload();
  }

  void reload() {
    setState(() {
      future = widget.repository.workspace(
        company,
        iso(month),
        iso(DateTime(month.year, month.month + 1, 0)),
        status: status,
        employee: employee,
      );
    });
  }

  Map<String, String> choices(List<Json> rows, String label) => {
    for (final r in rows) r['id'] as String: r[label].toString(),
  };
  Map<String, String> accounts(Json data) => {
    for (final a in objects(data['accounts']))
      a['id'] as String:
          '${a['employee_name']} | ${a['name']} | ${a['cycle_start']}',
  };
  Future<void> command(
    String title,
    String rpc,
    List<WorkflowField> fields, {
    Json fixed = const {},
    bool valuesObject = false,
    String? description,
  }) async {
    final ok = await workflowDialog(
      context,
      title: title,
      fields: fields,
      description: description,
      submit: (v, k) async {
        await widget.repository.command(
          rpc,
          valuesObject
              ? {'p_company_id': company, 'p_values': v}
              : {...fixed, ...v},
          k,
        );
      },
    );
    if (ok && mounted) reload();
  }

  Future<void> policy([Json seed = const {}]) async {
    final defaults = <String, dynamic>{
      'paid': true,
      'balance_required': true,
      'allow_negative': false,
      'annual_entitlement': '0',
      'accrual_frequency': 'none',
      'carry_forward_limit': '0',
      'maximum_balance': '0',
      'minimum_service_days': '0',
      'minimum_notice_days': '0',
      'document_required': false,
      'half_day_allowed': false,
      'approval_route': 'admin',
      'admin_override_allowed': false,
      'count_weekly_offs': false,
      'count_holidays': false,
      ...seed,
    };
    WorkflowField f(
      String key,
      String label, {
      bool number = false,
      bool integer = false,
      bool toggle = false,
      bool date = false,
      bool required = true,
      Map<String, String>? options,
    }) => WorkflowField(
      key,
      label,
      initial: defaults[key] ?? '',
      number: number,
      integer: integer,
      toggle: toggle,
      date: date,
      required: required,
      options: options,
    );
    await command(
      'Create leave policy version',
      'create_leave_policy',
      [
        f('code', 'Type code'),
        f('name', 'Type name'),
        f('effective_from', 'Effective from', date: true),
        f('effective_to', 'Effective until', date: true),
        f('paid', 'Paid leave', toggle: true),
        f('balance_required', 'Require available balance', toggle: true),
        f(
          'allow_negative',
          'Explicitly permit a negative balance',
          toggle: true,
        ),
        f('annual_entitlement', 'Annual entitlement (days)', number: true),
        f(
          'accrual_frequency',
          'Accrual',
          options: {
            'none': 'Opening balance only',
            'annual': 'At cycle start',
            'monthly': 'At completed month end',
          },
        ),
        f('carry_forward_limit', 'Carry-forward limit (days)', number: true),
        f('maximum_balance', 'Maximum balance (days)', number: true),
        f(
          'expiry_days',
          'Expiry days after cycle end (optional)',
          integer: true,
          required: false,
        ),
        f('minimum_service_days', 'Minimum service (days)', integer: true),
        f('minimum_notice_days', 'Minimum notice (days)', integer: true),
        f('document_required', 'Require supporting document', toggle: true),
        f('half_day_allowed', 'Allow half days', toggle: true),
        f(
          'approval_route',
          'Approval route',
          options: {
            'admin': 'Admin',
            'manager': 'Assigned Manager',
            'manager_admin': 'Assigned Manager, then Admin',
          },
        ),
        f(
          'admin_override_allowed',
          'Allow audited Admin overrides',
          toggle: true,
        ),
        f('count_weekly_offs', 'Count weekly off days as leave', toggle: true),
        f('count_holidays', 'Count holidays as leave', toggle: true),
      ],
      valuesObject: true,
      description:
          'Versions are retained. Use a non-overlapping effective range. Unlimited leave requires explicit permission for a negative ledger balance.',
    );
  }

  Future<void> calendar(Json data) async {
    final c = object(data['calendar']);
    final offs = (c['weekly_offs'] as List?) ?? [];
    final ok = await workflowDialog(
      context,
      title: 'Work calendar',
      fields: [
        for (var i = 0; i < 7; i++)
          WorkflowField(
            '$i',
            [
              'Sunday',
              'Monday',
              'Tuesday',
              'Wednesday',
              'Thursday',
              'Friday',
              'Saturday',
            ][i],
            toggle: true,
            initial: offs.contains(i),
          ),
      ],
      description:
          'Select weekly off days. Leave and payroll use this company calendar.',
      submit: (v, k) async {
        await widget.repository.command('save_work_calendar', {
          'p_company_id': company,
          'p_weekly_offs': [
            for (var i = 0; i < 7; i++)
              if (v['$i'] == true) i,
          ],
          'p_expected_version': c['row_version'] ?? 0,
        }, k);
      },
    );
    if (ok && mounted) reload();
  }

  Future<void> ledger(Json a) async {
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) => AlertDialog(
        title: Text('${a['name']} ledger'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: AsyncContent<Json>(
              future: widget.repository.ledger(company, a['id'] as String),
              onRetry: () {
                Navigator.pop(context);
                ledger(a);
              },
              builder: (d) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final e in objects(d['entries']))
                    ListTile(
                      title: Text('${e['kind']} | ${e['balance_delta']} days'),
                      subtitle: Text(
                        '${e['effective_date']} | Reserved ${e['reserved_delta']}\n${e['reason']}',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> download(Json r) async {
    try {
      final bytes = await widget.repository.download(
        r['attachment_id'] as String,
      );
      if (!mounted) return;
      await FilePicker.saveFile(fileName: 'leave-document', bytes: bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(e))));
      }
    }
  }

  Widget adminTools(Json d) => ExpansionTile(
    title: const Text('Leave policies and balances'),
    subtitle: const Text('Admin configuration - all changes are audited'),
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(
            onPressed: () => policy(),
            child: const Text('Add policy'),
          ),
          OutlinedButton(
            onPressed: () => calendar(d),
            child: const Text('Weekly off days'),
          ),
          OutlinedButton(
            onPressed: () => command(
              'Add holiday',
              'save_company_holiday',
              [
                const WorkflowField('p_date', 'Date', date: true),
                const WorkflowField('p_name', 'Holiday name'),
              ],
              fixed: {
                'p_company_id': company,
                'p_expected_version': 0,
                'p_remove': false,
              },
            ),
            child: const Text('Add holiday'),
          ),
          OutlinedButton(
            onPressed: objects(d['policies']).isEmpty
                ? null
                : () => command(
                    'Assign leave account',
                    'create_leave_account',
                    [
                      WorkflowField(
                        'p_employee_id',
                        'Employee',
                        options: choices(objects(d['employees']), 'name'),
                      ),
                      WorkflowField(
                        'p_policy_id',
                        'Policy version',
                        options: {
                          for (final p in objects(d['policies']))
                            p['id'] as String: '${p['name']} v${p['version']}',
                        },
                      ),
                      const WorkflowField(
                        'p_cycle_start',
                        'Annual cycle start (first of month)',
                        date: true,
                      ),
                    ],
                    fixed: {'p_company_id': company},
                  ),
            child: const Text('Assign account'),
          ),
          OutlinedButton(
            onPressed: accounts(d).isEmpty
                ? null
                : () =>
                      command('Adjust leave balance', 'adjust_leave_balance', [
                        WorkflowField(
                          'p_account_id',
                          'Account',
                          options: accounts(d),
                        ),
                        const WorkflowField(
                          'p_kind',
                          'Entry type',
                          options: {
                            'opening': 'Opening balance',
                            'adjustment': 'Adjustment',
                            'comp_off': 'Compensatory time',
                          },
                        ),
                        const WorkflowField(
                          'p_amount',
                          'Days (+ / -)',
                          number: true,
                        ),
                        const WorkflowField('p_reason', 'Reason', lines: 2),
                      ]),
            child: const Text('Balance entry'),
          ),
          OutlinedButton(
            onPressed: accounts(d).isEmpty
                ? null
                : () => command(
                    'Post eligible accruals',
                    'accrue_leave_account',
                    [
                      WorkflowField(
                        'p_account_id',
                        'Account',
                        options: accounts(d),
                      ),
                      WorkflowField(
                        'p_as_of',
                        'Through date',
                        date: true,
                        initial: d['today'],
                      ),
                    ],
                    description:
                        'Posts completed periods using the selected policy. Existing accruals cannot be duplicated.',
                  ),
            child: const Text('Post accrual'),
          ),
          OutlinedButton(
            onPressed: accounts(d).length < 2
                ? null
                : () =>
                      command('Carry forward balance', 'carry_leave_balance', [
                        WorkflowField(
                          'p_from_account',
                          'Previous account',
                          options: accounts(d),
                        ),
                        WorkflowField(
                          'p_to_account',
                          'Next account',
                          options: accounts(d),
                        ),
                        const WorkflowField('p_reason', 'Reason'),
                      ]),
            child: const Text('Carry forward'),
          ),
        ],
      ),
      for (final p in objects(d['policies']))
        ListTile(
          title: Text('${p['name']} | v${p['version']}'),
          subtitle: Text(
            '${p['effective_from']} | ${p['effective_to']}\n${p['paid'] == true ? 'Paid' : 'Unpaid'} | ${p['approval_route']} | Half days ${p['half_day_allowed'] == true ? 'allowed' : 'disabled'}',
          ),
          trailing: IconButton(
            tooltip: 'Create next version',
            onPressed: () =>
                policy({...p, 'effective_from': '', 'effective_to': ''}),
            icon: const Icon(Icons.add),
          ),
        ),
      for (final h in objects(d['holidays']))
        ListTile(
          title: Text('${h['holiday_date']} | ${h['name']}'),
          trailing: IconButton(
            tooltip: 'Remove holiday',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => command(
              'Remove holiday',
              'save_company_holiday',
              const [],
              fixed: {
                'p_company_id': company,
                'p_date': h['holiday_date'],
                'p_name': h['name'],
                'p_expected_version': h['row_version'],
                'p_remove': true,
              },
              description:
                  'Remove this holiday from future leave previews and unfinalized payroll calculations?',
            ),
          ),
        ),
    ],
  );
  Widget requestCard(Json r) => ContentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${r['employee_name']} | ${r['type_name']}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          '${r['start_date']} | ${r['end_date']} | ${r['day_part']} | ${r['units']} day(s)',
        ),
        Text('${r['status']} | Approval step ${r['current_step']}'),
        Text(r['reason'].toString()),
        for (final decision in objects(r['decisions']))
          Text(
            '${decision['decision']} | ${decision['reason']}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        Wrap(
          spacing: 8,
          children: [
            if (r['attachment_id'] != null)
              TextButton(
                onPressed: () => download(r),
                child: const Text('Download document'),
              ),
            if (r['can_review'] == true || r['can_override'] == true)
              for (final approve in [true, false])
                TextButton(
                  onPressed: () => command(
                    approve ? 'Approve leave' : 'Reject leave',
                    'decide_leave_request',
                    [
                      const WorkflowField(
                        'p_reason',
                        'Review reason',
                        lines: 2,
                      ),
                      if (r['can_review'] != true)
                        const WorkflowField(
                          'p_override',
                          'Use permitted Admin override',
                          toggle: true,
                          initial: false,
                        ),
                    ],
                    fixed: {
                      'p_request_id': r['id'],
                      'p_approve': approve,
                      'p_expected_version': r['row_version'],
                      'p_override': false,
                    },
                    description:
                        'Review the dates, supporting evidence and policy before recording this decision.',
                  ),
                  child: Text(approve ? 'Approve' : 'Reject'),
                ),
            if (r['can_cancel'] == true)
              TextButton(
                onPressed: () => command(
                  'Cancel leave request',
                  'cancel_leave_request',
                  [
                    const WorkflowField(
                      'p_reason',
                      'Cancellation reason',
                      lines: 2,
                    ),
                  ],
                  fixed: {
                    'p_request_id': r['id'],
                    'p_expected_version': r['row_version'],
                  },
                  description:
                      'The server releases the reservation or reverses the approved balance. Payroll-locked leave cannot be changed.',
                ),
                child: const Text('Cancel request'),
              ),
          ],
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => WorkspacePage(
    children: [
      PageHeader(
        title: 'Leave',
        subtitle: widget.membership.role == AppRole.employee
            ? 'Your balances, applications and history'
            : 'Team leave, approvals and availability',
        actions: [
          OutlinedButton.icon(
            onPressed: reload,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh'),
          ),
        ],
      ),
      AsyncContent<Json>(
        future: future,
        onRetry: reload,
        builder: (d) {
          if (d['available'] == false) {
            return const MessagePanel(
              icon: Icons.event_note_outlined,
              title: 'Leave setup is pending',
              message:
                  'Your administrator must activate the leave backend before policies, balances and requests are available.',
            );
          }
          final own = objects(d['accounts'])
              .where((a) => a['employee_id'] == widget.membership.employeeId)
              .toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.membership.isAdmin) adminTools(d),
              if (widget.membership.employeeId != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: own.isEmpty
                        ? null
                        : () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              useRootNavigator: false,
                              barrierDismissible: false,
                              builder: (_) => LeaveApplicationDialog(
                                repository: widget.repository,
                                company: company,
                                accounts: own,
                                today: d['today'] as String,
                                documentsReady: d['documents_ready'] == true,
                              ),
                            );
                            if (ok == true && mounted) reload();
                          },
                    icon: const Icon(Icons.add),
                    label: const Text('Apply for leave'),
                  ),
                ),
              const SizedBox(height: 16),
              Text('Balances', style: Theme.of(context).textTheme.titleLarge),
              if (objects(d['accounts']).isEmpty)
                const Text(
                  'No leave accounts assigned. An Admin can configure a policy and assign your annual cycle.',
                ),
              for (final a in objects(d['accounts']))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${a['name']} | ${a['employee_name']}'),
                  subtitle: Text(
                    '${a['cycle_start']} | ${a['cycle_end']}\n${object(a['policy'])['balance_required'] == true ? 'Available ${object(a['balance'])['available']}' : 'Unlimited by policy'} | Reserved ${object(a['balance'])['reserved']} | Used ${object(a['balance'])['used']}',
                  ),
                  trailing: TextButton(
                    onPressed: () => ledger(a),
                    child: const Text('Ledger'),
                  ),
                ),
              const Divider(height: 32),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: () {
                      month = DateTime(month.year, month.month - 1);
                      reload();
                    },
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      iso(month).substring(0, 7),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: () {
                      month = DateTime(month.year, month.month + 1);
                      reload();
                    },
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              DropdownButtonFormField<String>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Request status'),
                items: [
                  for (final s in [
                    'all',
                    'pending',
                    'approved',
                    'rejected',
                    'cancelled',
                  ])
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: (v) {
                  status = v!;
                  reload();
                },
              ),
              if (widget.membership.canViewDirectory)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: DropdownButtonFormField<String>(
                    initialValue: employee ?? '',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Employee'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('All accessible employees'),
                      ),
                      for (final e in objects(d['employees']))
                        DropdownMenuItem(
                          value: e['id'] as String,
                          child: Text(e['name'] as String),
                        ),
                    ],
                    onChanged: (v) {
                      employee = v == '' ? null : v;
                      reload();
                    },
                  ),
                ),
              const SizedBox(height: 16),
              ExpansionTile(
                title: const Text('Leave calendar'),
                children: [
                  if (objects(d['days']).isEmpty)
                    const ListTile(
                      title: Text('No reserved or approved leave this month.'),
                    ),
                  for (final day in objects(d['days']))
                    ListTile(
                      leading: const Icon(Icons.event_available_outlined),
                      title: Text('${day['work_date']} | ${day['day_part']}'),
                      subtitle: Text(
                        '${day['state']} | ${day['paid'] == true ? 'Paid' : 'Unpaid'} | ${objects(d['employees']).where((e) => e['id'] == day['employee_id']).map((e) => e['name']).join()}',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Requests and history',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (objects(d['requests']).isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Text('No requests match this month and filter.'),
                ),
              for (final r in objects(d['requests']))
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: requestCard(r),
                ),
            ],
          );
        },
      ),
    ],
  );
}
