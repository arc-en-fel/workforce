import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workforce_app/features/attendance/domain/attendance_models.dart';
import 'package:workforce_app/features/payroll/domain/payroll_repository.dart';
import 'package:workforce_app/features/payroll/presentation/payroll_screen.dart';
import 'package:workforce_app/features/workspace/domain/models.dart';
import 'package:workforce_app/core/widgets/workflow_command_dialog.dart';
import 'package:workforce_app/app/route_guard.dart';
import 'package:workforce_app/features/auth/application/session_controller.dart';
import 'auth_and_access_test.dart' show admin, manager;

const employee = Membership(
  id: 'employee-member',
  companyId: 'company-a',
  companyName: 'Test',
  companyTimezone: 'UTC',
  displayName: 'Test Employee',
  role: AppRole.employee,
  employeeId: 'employee-a',
);
final Json workspace = {
  'today': '2026-11-20',
  'policies': [],
  'components': [],
  'employees': [
    {'id': 'employee-a', 'name': 'Test Employee', 'status': 'active'},
  ],
  'agreements': [],
  'periods': [],
  'items': [],
  'adjustments': [],
};
void main() {
  test('money display never converts financial decimals through double', () {
    expect(displayAmount('9007199254740993.0100', 2), '9007199254740993.01');
    expect(displayAmount('0.0001', 4), '0.0001');
    expect(displayAmount('12.3400', 2), '12.34');
    expect(displayAmount('1.001', 2), '1.001');
    expect(displayAmount(null, 2), 'Not available');
  });
  test('Manager payroll direct route is rejected', () {
    expect(
      routeRedirect(
        path: '/payroll',
        status: SessionStatus.ready,
        hasSession: true,
        needsPasswordChange: false,
        role: AppRole.manager,
      ),
      '/home',
    );
  });
  test(
    'missing deployment does not hide a payroll authorization error',
    () async {
      final absent = PayrollRepository(
        (_, _) async => throw const PostgrestException(
          message: 'RPC missing',
          code: 'PGRST202',
        ),
      );
      expect((await absent.workspace('c', null))['available'], false);
      final denied = PayrollRepository(
        (_, _) async =>
            throw const PostgrestException(message: 'FORBIDDEN', code: '42501'),
      );
      await expectLater(
        denied.workspace('c', null),
        throwsA(isA<PostgrestException>()),
      );
    },
  );
  testWidgets(
    'Manager cannot start a salary query even through direct widget construction',
    (t) async {
      var calls = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PayrollScreen(
              repository: PayrollRepository((_, _) async {
                calls++;
                return workspace;
              }),
              membership: manager,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(calls, 0);
      expect(find.text('Access restricted'), findsOneWidget);
    },
  );
  testWidgets('old hosted backend has a safe payroll activation gate', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PayrollScreen(
            repository: PayrollRepository((_, _) async => {'available': false}),
            membership: admin,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Payroll setup is pending'), findsOneWidget);
    expect(find.text('Record payment'), findsNothing);
    expect(find.text('Add payroll policy'), findsNothing);
  });
  testWidgets(
    'Employee salary uses returned decimals and exposes no Admin actions',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PayrollScreen(
              repository: PayrollRepository(
                (_, _) async => {
                  ...workspace,
                  'items': [
                    {
                      'id': 'item-a',
                      'employee_name': 'Test Employee',
                      'period_start': '2020-10-01',
                      'currency': 'INR',
                      'currency_scale': 2,
                      'gross': '3235.0100',
                      'deductions': '310.0000',
                      'net': '2925.0100',
                      'outstanding': '1000.0000',
                      'payment_status': 'partially_paid',
                      'blockers': [],
                    },
                  ],
                },
              ),
              membership: employee,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Net INR 2925.01'), findsOneWidget);
      expect(find.text('Download payslip'), findsOneWidget);
      expect(find.text('Record payment'), findsNothing);
      expect(find.text('Salary and payroll configuration'), findsNothing);
    },
  );
  testWidgets(
    'salary agreement sends exact decimal strings with explicit employee and dates',
    (t) async {
      t.view.physicalSize = const Size(1000, 1500);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Json? sent;
      final repo = PayrollRepository((n, v) async {
        if (n == 'get_payroll_workspace') return workspace;
        expect(n, 'create_salary_agreement');
        sent = v;
        return {'id': 'agreement'};
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PayrollScreen(repository: repo, membership: admin),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Salary and payroll configuration'));
      await t.pumpAndSettle();
      await t.tap(find.text('Add salary agreement'));
      await t.pumpAndSettle();
      await t.tap(
        find.widgetWithText(DropdownButtonFormField<String>, 'Employee'),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Test Employee').last);
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextFormField, 'Effective from'),
        '2027-01-01',
      );
      await t.enterText(
        find.widgetWithText(TextFormField, 'Effective until'),
        '2027-12-31',
      );
      await t.tap(
        find.widgetWithText(
          DropdownButtonFormField<String>,
          'Base salary basis',
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Monthly').last);
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextFormField, 'Base rate'),
        '900719.0101',
      );
      await t.enterText(
        find.widgetWithText(TextFormField, 'Agreement reason'),
        'Authorized test agreement',
      );
      await t.tap(find.widgetWithText(FilledButton, 'Save'));
      await t.pumpAndSettle();
      expect(sent!['p_employee_id'], 'employee-a');
      expect(object(sent!['p_values'])['base_rate'], '900719.0101');
      expect(sent!['p_components'], isEmpty);
    },
  );
  testWidgets(
    'finalization is confirmed with current server version and a reason',
    (t) async {
      t.view.physicalSize = const Size(1000, 1500);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      Json? sent;
      final repo = PayrollRepository((n, v) async {
        if (n == 'get_payroll_workspace') {
          return {
            ...workspace,
            'periods': [
              {
                'id': 'p',
                'start_date': '2020-10-01',
                'end_date': '2020-10-31',
                'status': 'review',
                'revision': 2,
                'row_version': 7,
                'employees': ['employee-a'],
              },
            ],
          };
        }
        expect(n, 'review_payroll_period');
        sent = v;
        return {};
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PayrollScreen(repository: repo, membership: admin),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(
        find.widgetWithText(DropdownButtonFormField<String>, 'Payroll period'),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('2020-10-01 | review').last);
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Finalize'));
      await t.pumpAndSettle();
      expect(sent, isNull);
      expect(find.textContaining('Finalization is permanent.'), findsOneWidget);
      await t.enterText(
        find.widgetWithText(TextFormField, 'Review reason'),
        'Reviewed approved company rules',
      );
      await t.tap(find.widgetWithText(FilledButton, 'Save'));
      await t.pumpAndSettle();
      expect(sent!['p_expected_version'], 7);
      expect(sent!['p_finalize'], true);
      expect(sent!['p_key'], isA<String>());
    },
  );
  testWidgets('workflow command disables repeated taps while saving', (
    t,
  ) async {
    final complete = Completer<void>();
    var calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => workflowDialog(
                context,
                title: 'Confirm review',
                fields: const [],
                submit: (v, k) {
                  calls++;
                  return complete.future;
                },
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Save'));
    await t.pump();
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    expect(calls, 1);
    complete.complete();
    await t.pumpAndSettle();
  });
}
