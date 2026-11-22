import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workforce_app/core/widgets/workspace_widgets.dart';
import 'package:workforce_app/features/workspace/domain/models.dart';
import 'package:workforce_app/features/workspace/domain/workforce_repository.dart';
import 'package:workforce_app/features/workspace/presentation/employee_detail_screen.dart';
import 'package:workforce_app/features/workspace/presentation/employee_form_screen.dart';
import 'package:workforce_app/features/workspace/presentation/employee_list_screen.dart';
import 'package:workforce_app/features/workspace/presentation/access_screen.dart';
import 'package:workforce_app/features/workspace/presentation/invitation_dialog.dart';

const _admin = Membership(
  id: 'admin',
  companyId: 'company',
  companyName: 'Test Company',
  companyTimezone: 'Asia/Kolkata',
  displayName: 'Administrator',
  role: AppRole.admin,
);
const _manager = Membership(
  id: 'manager',
  companyId: 'company',
  companyName: 'Test Company',
  companyTimezone: 'Asia/Kolkata',
  displayName: 'Team Manager',
  role: AppRole.manager,
);
final _employee = Employee(
  id: 'employee',
  companyId: 'company',
  employeeCode: 'EMP001',
  fullName: 'Test Employee',
  employmentType: 'regular',
  hireDate: DateTime(2026, 1, 1),
  status: 'active',
  rowVersion: 1,
  email: 'private@example.com',
  phone: '+123456789',
);

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

class _Repository extends WorkforceRepository {
  int branchReads = 0, saveCalls = 0;
  final searches = <String>[];
  final offsets = <int>[];
  final saveResult = Completer<Employee>();
  final revoked = <String>[];
  int inviteCalls = 0;
  AppRole? invitedRole;
  String? invitedEmployee, invitedEmail;
  @override
  Future<List<AccessMember>> accessMembers(String companyId) async => [];
  @override
  Future<List<PendingInvitation>> pendingInvitations(String companyId) async =>
      revoked.isNotEmpty
      ? []
      : [
          PendingInvitation(
            id: 'invite',
            email: 'invitee@example.test',
            role: AppRole.employee,
            deliveryStatus: inviteCalls == 0 ? 'failed' : 'sent',
            expiresAt: DateTime.now().add(const Duration(days: 1)),
            employeeId: 'employee',
          ),
        ];
  @override
  Future<void> revokeInvitation(String invitationId) async {
    revoked.add(invitationId);
  }

  @override
  Future<Map<String, dynamic>> invite({
    required String companyId,
    required String email,
    required AppRole role,
    required String idempotencyKey,
    String? employeeId,
  }) async {
    inviteCalls++;
    invitedRole = role;
    invitedEmployee = employeeId;
    invitedEmail = email;
    return {'status': 'sent', 'existing_account': false};
  }

  @override
  Future<List<Branch>> branches(String companyId) async {
    branchReads++;
    return [];
  }

  @override
  Future<List<ManagerOption>> managers(String companyId) async => [];
  @override
  Future<Employee> employee(String employeeId) async => _employee;
  @override
  Future<EmployeePage> employees(
    String companyId, {
    String search = '',
    String status = 'all',
    int offset = 0,
    int limit = 25,
  }) async {
    searches.add(search);
    offsets.add(offset);
    return EmployeePage(items: [_employee], total: 30);
  }

  @override
  Future<Employee> saveEmployee(
    String companyId,
    Map<String, dynamic> values,
    String idempotencyKey,
  ) {
    saveCalls++;
    return saveResult.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Admin Access invites Manager without an employee association', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      _host(AccessScreen(repository: repository, membership: _admin)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invite user'));
    await tester.pumpAndSettle();
    final roles = tester.widget<DropdownButtonFormField<AppRole>>(
      find.byType(DropdownButtonFormField<AppRole>),
    );
    expect(roles.initialValue, AppRole.manager);
    await tester.tap(find.byType(DropdownButtonFormField<AppRole>));
    await tester.pumpAndSettle();
    expect(find.text('Employee'), findsNothing);
    await tester.tap(find.text('Manager').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email address'),
      ' Manager@Example.test ',
    );
    await tester.tap(find.text('Send invitation'));
    await tester.pumpAndSettle();
    expect(repository.invitedRole, AppRole.manager);
    expect(repository.invitedEmployee, isNull);
    expect(repository.invitedEmail, 'manager@example.test');
    expect(find.text('Invitation ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Admin employee profile invitation links Employee access to the selected record',
    (tester) async {
      final repository = _Repository();
      await tester.pumpWidget(
        _host(
          EmployeeDetailScreen(
            repository: repository,
            membership: _admin,
            employeeId: _employee.id,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Invite app access'));
      await tester.tap(find.text('Invite app access'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DropdownButtonFormField<AppRole>>(
              find.byType(DropdownButtonFormField<AppRole>),
            )
            .initialValue,
        AppRole.employee,
      );
      await tester.tap(find.text('Send invitation'));
      await tester.pumpAndSettle();
      expect(repository.invitedRole, AppRole.employee);
      expect(repository.invitedEmployee, _employee.id);
      expect(repository.invitedEmail, _employee.email);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Manager cannot open Access or an invitation even through a direct call',
    (tester) async {
      final repository = _Repository();
      await tester.pumpWidget(
        _host(AccessScreen(repository: repository, membership: _manager)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Access restricted'), findsOneWidget);
      expect(find.text('Invite user'), findsNothing);
      expect(
        await showInvitationDialog(
          tester.element(find.byType(AccessScreen)),
          repository: repository,
          membership: _manager,
        ),
        isFalse,
      );
      expect(repository.inviteCalls, 0);
    },
  );

  testWidgets('admin can retry a failed invitation and explicitly revoke it', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      _host(AccessScreen(repository: repository, membership: _admin)),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Retry delivery'));
    await tester.tap(find.text('Retry delivery'));
    await tester.pumpAndSettle();
    expect(repository.inviteCalls, 1);
    expect(find.text('Retry delivery'), findsNothing);
    await tester.ensureVisible(find.text('Revoke'));
    await tester.tap(find.text('Revoke'));
    await tester.pumpAndSettle();
    expect(repository.revoked, isEmpty);
    await tester.tap(find.text('Revoke invitation'));
    await tester.pumpAndSettle();
    expect(repository.revoked, ['invite']);
    expect(find.text('No pending invitations'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('employee directory fits a narrow phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: Scaffold(
          body: EmployeeListScreen(
            repository: _Repository(),
            membership: _admin,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test(
    'command keys remain stable for retries and rotate for edited input',
    () {
      final operation = OperationKey();
      final first = operation.forPayload({'name': 'One', 'version': 1});
      expect(operation.forPayload({'name': 'One', 'version': 1}), first);
      expect(operation.forPayload({'name': 'Two', 'version': 1}), isNot(first));
    },
  );

  testWidgets('manager cannot load or use employee create form', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      _host(EmployeeFormScreen(repository: repository, membership: _manager)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Access restricted'), findsOneWidget);
    expect(find.text('Create employee'), findsNothing);
    expect(repository.branchReads, 0);
  });

  testWidgets('manager work profile hides private contacts and admin actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        EmployeeDetailScreen(
          repository: _Repository(),
          membership: _manager,
          employeeId: 'employee',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Test Employee'), findsOneWidget);
    expect(find.text('private@example.com'), findsNothing);
    expect(find.text('Private contact details'), findsNothing);
    expect(find.text('Edit details'), findsNothing);
    expect(find.text('Deactivate'), findsNothing);
  });

  testWidgets('search waits for debounce and requests server pagination', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      _host(EmployeeListScreen(repository: repository, membership: _manager)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Ana');
    await tester.pump(const Duration(milliseconds: 200));
    expect(repository.searches, ['']);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(repository.searches.last, 'Ana');
    await tester.ensureVisible(find.byTooltip('Next page'));
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(repository.offsets.last, 25);
    expect(repository.searches.last, 'Ana');
  });

  testWidgets(
    'employee save validates required fields and blocks double submission',
    (tester) async {
      final repository = _Repository();
      await tester.pumpWidget(
        _host(EmployeeFormScreen(repository: repository, membership: _admin)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name *'),
        'New Employee',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Employee code *'),
        'EMP002',
      );
      final save = find.widgetWithText(FilledButton, 'Create employee');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pump();
      expect(repository.saveCalls, 1);
      expect(find.text('Saving…'), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Saving…'),
      );
      expect(button.onPressed, isNull);
      // Remove the screen before ending the pending request to exercise disposal.
      await tester.pumpWidget(const SizedBox());
      repository.saveResult.complete(_employee);
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
