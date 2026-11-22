import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/workspace_widgets.dart';
import '../../../core/widgets/workflow_command_dialog.dart';
import '../../../core/errors/app_error.dart';
import '../../attendance/domain/attendance_models.dart';
import '../../workspace/domain/models.dart';
import '../domain/payroll_repository.dart';

class PayrollScreen extends StatefulWidget {
  const PayrollScreen({
    super.key,
    required this.repository,
    required this.membership,
  });
  final PayrollRepository repository;
  final Membership membership;
  @override
  State<PayrollScreen> createState() => _PayrollState();
}

class _PayrollState extends State<PayrollScreen> {
  late Future<Json> future;
  String? selectedPeriod;
  bool downloading = false;
  String get company => widget.membership.companyId;
  @override
  void initState() {
    super.initState();
    if (widget.membership.role == AppRole.manager) {
      future = Future.value({});
    } else {
      reload();
    }
  }

  void reload() {
    setState(() {
      future = widget.repository.workspace(company, selectedPeriod);
    });
  }

  String amount(Json row, String key) =>
      '${row['currency'] ?? ''} ${displayAmount(row[key], (row['currency_scale'] as num?)?.toInt() ?? 2)}';
  Future<void> command(
    String title,
    String rpc,
    List<WorkflowField> fields, {
    Json fixed = const {},
    bool nested = false,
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
          nested
              ? {
                  ...fixed,
                  if (rpc == 'add_payroll_adjustment')
                    'p_employee_id': v['employee'],
                  'p_values': {...v}..remove('employee'),
                }
              : {...fixed, ...v},
          k,
        );
      },
    );
    if (ok && mounted) reload();
  }

  Future<void> policy() async => command(
    'Payroll policy version',
    'create_payroll_policy',
    [
      const WorkflowField('effective_from', 'Effective from', date: true),
      const WorkflowField('effective_to', 'Effective until', date: true),
      const WorkflowField(
        'monthly_divisor',
        'Monthly proration divisor',
        options: {
          'calendar_days': 'Calendar days in payroll month',
          'working_days': 'Working days in payroll month',
        },
      ),
      const WorkflowField(
        'paid_weekly_offs',
        'Pay weekly off days',
        toggle: true,
      ),
      const WorkflowField(
        'paid_holidays',
        'Pay company holidays',
        toggle: true,
      ),
      const WorkflowField(
        'daily_hours',
        'Hours per paid leave / non-working day',
        number: true,
      ),
      const WorkflowField(
        'currency_scale',
        'Currency decimal places (0-4)',
        integer: true,
      ),
      const WorkflowField(
        'rounding',
        'Rounding rule',
        options: {'half_up': 'Round each complete component half up'},
      ),
      const WorkflowField(
        'separate_reviewer',
        'Require different reviewing and finalizing Admins',
        toggle: true,
      ),
      const WorkflowField(
        'statutory_reviewed',
        'Company statutory and deduction rules have been reviewed',
        toggle: true,
      ),
      const WorkflowField(
        'finalization_enabled',
        'Permit finalization under this policy',
        toggle: true,
      ),
      const WorkflowField(
        'rules_note',
        'Document the approved business and deduction rules',
        lines: 4,
      ),
    ],
    fixed: {'p_company_id': company},
    nested: true,
    description:
        'No statutory rates are supplied automatically. Working-day divisors require unpaid holidays and weekly offs. Leave finalization disabled until your company rules are approved.',
  );
  Future<void> agreement(Json data) async {
    final components = objects(data['components']);
    final ok = await workflowDialog(
      context,
      title: 'Salary agreement',
      description:
          'Agreements have non-overlapping effective dates. Amounts are kept as decimals. Components use the selected company payroll divisor; calendar proration follows employment dates.',
      fields: [
        WorkflowField(
          'employee',
          'Employee',
          options: {
            for (final e in objects(data['employees']))
              e['id'] as String: e['name'] as String,
          },
        ),
        const WorkflowField('effective_from', 'Effective from', date: true),
        const WorkflowField('effective_to', 'Effective until', date: true),
        const WorkflowField(
          'pay_basis',
          'Base salary basis',
          options: {
            'monthly': 'Monthly',
            'daily': 'Per payable day',
            'hourly': 'Per approved hour',
          },
        ),
        const WorkflowField('base_rate', 'Base rate', number: true),
        const WorkflowField('reason', 'Agreement reason', lines: 2),
        for (final c in components) ...[
          WorkflowField(
            '${c['id']}_include',
            'Include ${c['name']} (${c['kind']})',
            toggle: true,
          ),
          WorkflowField(
            '${c['id']}_calculation',
            '${c['name']} calculation',
            initial: 'paid_prorated',
            options: {
              'paid_prorated': 'Amount x payable days / divisor',
              'calendar_prorated':
                  'Amount x employed calendar days / month days',
              'percent_base': 'Percentage of calculated base salary',
            },
          ),
          WorkflowField(
            '${c['id']}_amount',
            '${c['name']} amount / percentage',
            number: true,
            initial: '0',
          ),
        ],
      ],
      submit: (v, k) async {
        await widget.repository.command('create_salary_agreement', {
          'p_company_id': company,
          'p_employee_id': v['employee'],
          'p_values': {
            for (final n in [
              'effective_from',
              'effective_to',
              'pay_basis',
              'base_rate',
              'reason',
            ])
              n: v[n],
          },
          'p_components': [
            for (final c in components)
              if (v['${c['id']}_include'] == true)
                {
                  'component_id': c['id'],
                  'calculation': v['${c['id']}_calculation'],
                  'amount': v['${c['id']}_amount'],
                },
          ],
        }, k);
      },
    );
    if (ok && mounted) reload();
  }

  Future<void> createPeriod(Json d) async {
    final employees = objects(d['employees']);
    final ok = await workflowDialog(
      context,
      title: 'Create payroll draft',
      fields: [
        const WorkflowField('start', 'Month start (YYYY-MM-01)', date: true),
        WorkflowField(
          'policy',
          'Policy version',
          options: {
            for (final p in objects(d['policies']))
              p['id'] as String:
                  'v${p['version']} | ${p['effective_from']} | ${p['effective_to']}',
          },
        ),
        for (final e in employees)
          WorkflowField(
            e['id'] as String,
            '${e['name']} (${e['status']})',
            toggle: true,
          ),
      ],
      description:
          'Select the employees included in this month. No payment is initiated.',
      submit: (v, k) async {
        final result = await widget.repository.command(
          'create_payroll_period',
          {
            'p_company_id': company,
            'p_start': v['start'],
            'p_policy_id': v['policy'],
            'p_employee_ids': [
              for (final e in employees)
                if (v[e['id']] == true) e['id'],
            ],
          },
          k,
        );
        selectedPeriod = result['id'] as String;
      },
    );
    if (ok && mounted) reload();
  }

  Future<void> download(Json row) async {
    if (downloading) return;
    setState(() => downloading = true);
    try {
      final bytes = await widget.repository.payslip(row['id'] as String);
      if (!mounted) return;
      await FilePicker.saveFile(
        fileName: 'payslip-${row['period_start']}.pdf',
        bytes: bytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(e))));
      }
    } finally {
      if (mounted) setState(() => downloading = false);
    }
  }

  Future<void> export(Json d) async {
    String cell(Object? v) {
      var s = (v ?? '').toString();
      if (RegExp(r'^[=+\-@\t\r]').hasMatch(s)) s = "'$s";
      return '"${s.replaceAll('"', '""')}"';
    }

    final rows = [
      [
        'Employee',
        'Period start',
        'Currency',
        'Gross',
        'Deductions',
        'Net',
        'Paid',
        'Outstanding',
      ],
      for (final i in objects(d['items']))
        [
          i['employee_name'],
          i['period_start'],
          i['currency'],
          i['gross'],
          i['deductions'],
          i['net'],
          i['paid'],
          i['outstanding'],
        ],
    ];
    try {
      await FilePicker.saveFile(
        fileName: 'payroll-report.csv',
        bytes: Uint8List.fromList(
          utf8.encode(rows.map((r) => r.map(cell).join(',')).join('\r\n')),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(e))));
      }
    }
  }

  Future<void> detail(Json row, bool finalized, String today) async {
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) => AlertDialog(
        title: Text('${row['employee_name']} | ${row['period_start']}'),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: AsyncContent<Json>(
              future: widget.repository.item(row['id'] as String),
              onRetry: () {
                Navigator.pop(context);
                detail(row, finalized, today);
              },
              builder: (d) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Net ${amount(d, 'net')} | Outstanding ${amount(d, 'outstanding')}',
                  ),
                  Text('Snapshot ${d['source_hash']}'),
                  for (final l in objects(d['lines']))
                    ListTile(
                      title: Text(l['name'].toString()),
                      subtitle: Text(l['kind'].toString()),
                      trailing: Text(
                        displayAmount(
                          l['amount'],
                          (d['currency_scale'] as num).toInt(),
                        ),
                      ),
                    ),
                  ExpansionTile(
                    title: const Text('Daily calculation evidence'),
                    children: [
                      for (final day in objects(object(d['snapshot'])['days']))
                        ListTile(
                          title: Text(
                            '${day['date']} | ${day['effective_status']}',
                          ),
                          subtitle: Text(
                            'Payable days ${day['payable_units']} | Approved paid hours ${day['paid_hours'] ?? 'Not recorded'}\nPaid leave ${day['paid_leave_units']} | Unpaid leave ${day['unpaid_leave_units']}',
                          ),
                        ),
                    ],
                  ),
                  const Text('Payment records (no transfers)'),
                  for (final p in objects(d['payments']))
                    ListTile(
                      title: Text(
                        '${p['paid_on']} | ${p['amount']} | ${p['method']}',
                      ),
                      subtitle: Text('${p['reference']}\n${p['reason']}'),
                      trailing:
                          widget.membership.isAdmin &&
                              p['reverses_id'] == null &&
                              p['reversed'] != true
                          ? IconButton(
                              tooltip: 'Reverse payment record',
                              icon: const Icon(Icons.undo),
                              onPressed: () async {
                                Navigator.pop(context);
                                await command(
                                  'Reverse payment record',
                                  'record_payroll_payment',
                                  [
                                    const WorkflowField(
                                      'p_reference',
                                      'Reversal reference',
                                    ),
                                    const WorkflowField(
                                      'p_reason',
                                      'Reason',
                                      lines: 2,
                                    ),
                                  ],
                                  fixed: {
                                    'p_item_id': d['id'],
                                    'p_amount': null,
                                    'p_method': p['method'],
                                    'p_paid_on': today,
                                    'p_reverse_id': p['id'],
                                  },
                                  description:
                                      'This appends a reversal record and restores the outstanding balance. It does not move money.',
                                );
                              },
                            )
                          : null,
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

  Widget adminConfiguration(Json d) => ExpansionTile(
    title: const Text('Salary and payroll configuration'),
    subtitle: const Text('Admin only - versioned policies and agreements'),
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(
            onPressed: policy,
            child: const Text('Add payroll policy'),
          ),
          OutlinedButton(
            onPressed: () => command(
              'Create salary component',
              'create_salary_component',
              [
                const WorkflowField(
                  'p_code',
                  'Code (uppercase / digits / underscore)',
                ),
                const WorkflowField('p_name', 'Component name'),
                const WorkflowField(
                  'p_kind',
                  'Component type',
                  options: {'earning': 'Earning', 'deduction': 'Deduction'},
                ),
              ],
              fixed: {'p_company_id': company},
            ),
            child: const Text('Add component'),
          ),
          OutlinedButton(
            onPressed: objects(d['employees']).isEmpty
                ? null
                : () => agreement(d),
            child: const Text('Add salary agreement'),
          ),
          OutlinedButton(
            onPressed: objects(d['policies']).isEmpty
                ? null
                : () => createPeriod(d),
            child: const Text('Create payroll draft'),
          ),
        ],
      ),
      for (final p in objects(d['policies']))
        ListTile(
          title: Text('Policy v${p['version']} | ${p['monthly_divisor']}'),
          subtitle: Text(
            '${p['effective_from']} | ${p['effective_to']}\nFinalization ${p['finalization_enabled'] == true ? 'enabled' : 'disabled'} | ${p['rules_note']}',
          ),
        ),
    ],
  );
  Widget periodActions(Json d, Json p) => ContentCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${p['start_date']} | ${p['end_date']} | ${p['status']}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text('Calculation revision ${p['revision']}'),
        if (p['status'] != 'finalized')
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => command(
                  'Calculate payroll',
                  'calculate_payroll_period',
                  const [],
                  fixed: {
                    'p_period_id': p['id'],
                    'p_expected_version': p['row_version'],
                  },
                  description:
                      'Calculate from current salary agreements, reviewed attendance, approved leave and explicit adjustments. Previous calculation snapshots are retained.',
                ),
                child: const Text('Calculate / refresh'),
              ),
              if (p['status'] == 'calculated' || p['status'] == 'review')
                FilledButton(
                  onPressed: () => command(
                    p['status'] == 'review'
                        ? 'Finalize payroll'
                        : 'Review payroll',
                    'review_payroll_period',
                    [
                      const WorkflowField(
                        'p_reason',
                        'Review reason',
                        lines: 2,
                      ),
                    ],
                    fixed: {
                      'p_period_id': p['id'],
                      'p_expected_version': p['row_version'],
                      'p_finalize': p['status'] == 'review',
                    },
                    description: p['status'] == 'review'
                        ? 'Finalization is permanent. It freezes this calculation and locks attendance and leave for the selected employees and period.'
                        : 'Confirm that the calculation and supporting records have been reviewed.',
                  ),
                  child: Text(
                    p['status'] == 'review' ? 'Finalize' : 'Mark reviewed',
                  ),
                ),
              OutlinedButton(
                onPressed: () => command(
                  'Payroll adjustment',
                  'add_payroll_adjustment',
                  [
                    WorkflowField(
                      'employee',
                      'Employee',
                      options: {
                        for (final e in objects(d['employees']))
                          if ((p['employees'] as List).contains(e['id']))
                            e['id'] as String: e['name'] as String,
                      },
                    ),
                    const WorkflowField(
                      'kind',
                      'Type',
                      options: {'earning': 'Earning', 'deduction': 'Deduction'},
                    ),
                    const WorkflowField(
                      'category',
                      'Category',
                      options: {
                        'bonus': 'Bonus',
                        'overtime': 'Approved overtime hours',
                        'advance_recovery': 'Advance recovery',
                        'expense': 'Approved expense',
                        'fine': 'Authorized fine',
                        'adjustment': 'Prior-period / other adjustment',
                      },
                    ),
                    const WorkflowField(
                      'quantity',
                      'Quantity / hours',
                      number: true,
                    ),
                    const WorkflowField(
                      'unit_rate',
                      'Approved amount per unit / hour',
                      number: true,
                    ),
                    const WorkflowField(
                      'source_item_id',
                      'Prior finalized payroll item ID (optional)',
                      required: false,
                    ),
                    const WorkflowField(
                      'reason',
                      'Evidence and reason',
                      lines: 3,
                    ),
                  ],
                  fixed: {'p_period_id': p['id']},
                  nested: true,
                  description:
                      'Use only approved company amounts. The server multiplies quantity and rate exactly. This changes the draft and requires recalculation.',
                ),
                child: const Text('Add adjustment'),
              ),
            ],
          ),
        if (p['status'] == 'finalized')
          const Text(
            'Finalized snapshot. Corrections belong in an audited adjustment in a later period.',
          ),
        for (final a in objects(
          d['adjustments'],
        ).where((a) => a['period_id'] == p['id']))
          ListTile(
            title: Text(
              '${a['category']} | ${a['quantity']} | ${a['unit_rate']}',
            ),
            subtitle: Text(
              '${a['reason']}${a['voided'] == true ? ' | Voided' : ''}',
            ),
            trailing: a['voided'] != true && p['status'] != 'finalized'
                ? IconButton(
                    tooltip: 'Void adjustment',
                    icon: const Icon(Icons.undo),
                    onPressed: () => command(
                      'Void adjustment',
                      'void_payroll_adjustment',
                      [const WorkflowField('p_reason', 'Reason')],
                      fixed: {'p_adjustment_id': a['id']},
                    ),
                  )
                : null,
          ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    if (widget.membership.role == AppRole.manager) {
      return const AccessDeniedPanel();
    }
    return WorkspacePage(
      children: [
        PageHeader(
          title: widget.membership.isAdmin ? 'Payroll' : 'My salary',
          subtitle: widget.membership.isAdmin
              ? 'Salary agreements, reviewed calculations and payment records'
              : 'Your agreements, finalized salary history and payslips',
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
                icon: Icons.payments_outlined,
                title: 'Payroll setup is pending',
                message:
                    'Payroll will be available after your administrator activates the backend and configures company salary rules.',
              );
            }
            final periods = objects(d['periods']);
            final selected = periods
                .where((p) => p['id'] == selectedPeriod)
                .firstOrNull;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.membership.isAdmin) adminConfiguration(d),
                ExpansionTile(
                  title: const Text('Salary agreements'),
                  children: [
                    if (objects(d['agreements']).isEmpty)
                      const ListTile(
                        title: Text('No salary agreements available.'),
                      ),
                    for (final a in objects(d['agreements']))
                      ListTile(
                        title: Text(
                          '${a['employee_name']} | ${a['currency']} ${a['base_rate']} / ${a['pay_basis']}',
                        ),
                        subtitle: Text(
                          '${a['effective_from']} | ${a['effective_to']}\n${objects(a['components']).map((c) => '${c['name']}: ${c['amount']} (${c['calculation']})').join('\n')}',
                        ),
                      ),
                  ],
                ),
                if (widget.membership.isAdmin) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey(selectedPeriod),
                    initialValue: selectedPeriod ?? '',
                    decoration: const InputDecoration(
                      labelText: 'Payroll period',
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('All periods'),
                      ),
                      for (final p in periods)
                        DropdownMenuItem(
                          value: p['id'] as String,
                          child: Text('${p['start_date']} | ${p['status']}'),
                        ),
                    ],
                    onChanged: (v) {
                      selectedPeriod = v == '' ? null : v;
                      reload();
                    },
                  ),
                  const SizedBox(height: 16),
                  if (selected != null) periodActions(d, selected),
                  if (objects(d['items']).isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => export(d),
                        icon: const Icon(Icons.download),
                        label: const Text('Export salary report'),
                      ),
                    ),
                ],
                const SizedBox(height: 20),
                Text(
                  widget.membership.isAdmin
                      ? 'Calculated salary'
                      : 'Finalized salary history',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (objects(d['items']).isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No calculated salary available for this selection.',
                    ),
                  ),
                for (final i in objects(d['items']))
                  Builder(
                    builder: (context) {
                      final finalized =
                          !widget.membership.isAdmin ||
                          periods.any(
                            (p) =>
                                p['id'] == i['period_id'] &&
                                p['status'] == 'finalized',
                          );
                      return Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: ContentCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${i['employee_name']} | ${i['period_start']}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                'Gross ${amount(i, 'gross')} | Deductions ${amount(i, 'deductions')}',
                              ),
                              Text(
                                'Net ${amount(i, 'net')}',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              Text(
                                finalized
                                    ? '${i['payment_status']} | Outstanding ${amount(i, 'outstanding')}'
                                    : 'Draft calculation - subject to review',
                              ),
                              for (final b in objects(i['blockers']))
                                Text(
                                  'Resolve: ${b['code']} ${b['date'] ?? ''}',
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              Wrap(
                                spacing: 8,
                                children: [
                                  TextButton(
                                    onPressed: () => detail(
                                      i,
                                      finalized,
                                      d['today'] as String,
                                    ),
                                    child: const Text(
                                      'Calculation and payments',
                                    ),
                                  ),
                                  if (finalized)
                                    TextButton.icon(
                                      onPressed: downloading
                                          ? null
                                          : () => download(i),
                                      icon: const Icon(Icons.picture_as_pdf),
                                      label: const Text('Download payslip'),
                                    ),
                                  if (finalized && widget.membership.isAdmin)
                                    TextButton(
                                      onPressed: () => command(
                                        'Record payment',
                                        'record_payroll_payment',
                                        [
                                          const WorkflowField(
                                            'p_amount',
                                            'Amount already paid',
                                            number: true,
                                          ),
                                          const WorkflowField(
                                            'p_method',
                                            'Method',
                                            options: {
                                              'bank': 'Bank',
                                              'cash': 'Cash',
                                              'cheque': 'Cheque',
                                              'other': 'Other',
                                            },
                                          ),
                                          const WorkflowField(
                                            'p_reference',
                                            'Unique reference',
                                          ),
                                          WorkflowField(
                                            'p_paid_on',
                                            'Paid on',
                                            date: true,
                                            initial: d['today'],
                                          ),
                                          const WorkflowField(
                                            'p_reason',
                                            'Payment note',
                                            lines: 2,
                                          ),
                                        ],
                                        fixed: {
                                          'p_item_id': i['id'],
                                          'p_reverse_id': null,
                                        },
                                        description:
                                            'Record a completed payment. This app does not initiate transfers. The amount cannot exceed the outstanding balance.',
                                      ),
                                      child: const Text('Record payment'),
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
          },
        ),
      ],
    );
  }
}
