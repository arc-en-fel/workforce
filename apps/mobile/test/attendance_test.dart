import 'package:workforce_app/features/attendance/presentation/attendance_settings_screen.dart';
import 'package:workforce_app/features/attendance/presentation/attendance_approvals_screen.dart';
import 'package:workforce_app/features/attendance/presentation/attendance_detail_screen.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workforce_app/app/workforce_app.dart';
import 'package:workforce_app/features/auth/application/session_controller.dart';
import 'package:workforce_app/features/attendance/application/punch_controller.dart';
import 'package:workforce_app/features/attendance/domain/attendance_models.dart';
import 'package:workforce_app/features/attendance/domain/location_service.dart';
import 'package:workforce_app/features/attendance/presentation/attendance_edit_dialog.dart';
import 'package:workforce_app/features/attendance/presentation/attendance_screen.dart';
import 'package:workforce_app/features/workspace/domain/models.dart';
import 'support/attendance_fakes.dart';
import 'auth_and_access_test.dart' show TestAuth, TestWorkspace, admin;

void main() {
  test('unmarked attendance never invents hours or absence', () {
    final record = AttendanceRecord({});
    expect(record.status, 'unmarked');
    expect(record.workedMinutes, isNull);
    expect(record.version, 0);
    expect(minutesLabel(null), 'Not recorded');
  });
  test('permission denial never sends a punch', () async {
    final repo = TestAttendance(),
        location = TestLocation()
          ..handler = () async =>
              throw const LocationFailure('Permission denied');
    final controller = PunchController(
      repository: repo,
      location: location,
      company: 'a',
    );
    addTearDown(controller.dispose);
    expect(await controller.submit('in'), isFalse);
    expect(repo.calls, isEmpty);
    expect(controller.error, 'Permission denied');
    expect(controller.retryPending, isFalse);
  });
  test('duplicate taps share one capture and one server operation', () async {
    final fix = Completer<LocationFix>();
    final repo = TestAttendance(),
        location = TestLocation()..handler = () => fix.future;
    final controller = PunchController(
      repository: repo,
      location: location,
      company: 'a',
    );
    addTearDown(controller.dispose);
    final first = controller.submit('in');
    expect(await controller.submit('in'), isFalse);
    fix.complete(const LocationFix(19, 72, 10));
    expect(await first, isTrue);
    expect(location.calls, 1);
    expect(repo.calls.length, 1);
    expect(
      repo.calls.single.$2.keys,
      unorderedEquals([
        'p_company_id',
        'p_kind',
        'p_latitude',
        'p_longitude',
        'p_accuracy_m',
        'p_idempotency_key',
      ]),
    );
  });
  test(
    'uncertain network retry retains coordinates, operation and retry key',
    () async {
      final repo = TestAttendance(), location = TestLocation();
      repo.handler = (_, _) async {
        if (repo.calls.length == 1) throw TimeoutException('network');
        return {'pending_review': true};
      };
      final controller = PunchController(
        repository: repo,
        location: location,
        company: 'a',
      );
      addTearDown(controller.dispose);
      expect(await controller.submit('in'), isFalse);
      expect(controller.retryPending, isTrue);
      expect(await controller.submit('out'), isTrue);
      expect(repo.calls[0].$2, repo.calls[1].$2);
      expect(location.calls, 1);
      expect(controller.message, contains('pending approval'));
    },
  );
  test(
    'disposed workspace cannot submit a location captured after account switch',
    () async {
      final fix = Completer<LocationFix>();
      final repo = TestAttendance(),
          location = TestLocation()..handler = () => fix.future;
      final controller = PunchController(
        repository: repo,
        location: location,
        company: 'a',
      );
      final result = controller.submit('in');
      controller.dispose();
      fix.complete(const LocationFix(19, 72, 10));
      expect(await result, isFalse);
      expect(repo.calls, isEmpty);
    },
  );
  test('definitive server rejection clears pending retry', () async {
    final repo = TestAttendance()
      ..handler = (_, _) async => throw const PostgrestException(
        message: 'GPS_NOT_CONFIGURED',
        code: '22023',
      );
    final controller = PunchController(
      repository: repo,
      location: TestLocation(),
      company: 'a',
    );
    addTearDown(controller.dispose);
    expect(await controller.submit('in'), isFalse);
    expect(controller.retryPending, isFalse);
    expect(controller.error, contains('configure'));
  });
  testWidgets(
    'manual marking validates reason and sends actual day/version once',
    (tester) async {
      final repo = TestAttendance(), completion = Completer<Json>();
      repo.handler = (_, _) => completion.future;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttendanceEditDialog(
              repository: repo,
              company: 'company-a',
              employee: 'employee-a',
              date: '2026-11-16',
              timezone: 'Asia/Kolkata',
              record: AttendanceRecord({
                'row_version': 4,
                'status': 'unmarked',
              }),
              correction: false,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Save attendance'));
      await tester.pump();
      expect(repo.calls, isEmpty);
      expect(find.text('Enter at least 5 characters.'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Reason'),
        'Reviewed shift register',
      );
      await tester.tap(find.text('Save attendance'));
      await tester.pump();
      expect(repo.calls.length, 1);
      expect(repo.calls.single.$1, 'mark_attendance');
      expect(repo.calls.single.$2['p_expected_version'], 4);
      expect(repo.calls.single.$2['p_date'], '2026-11-16');
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      completion.complete({});
      await tester.pumpAndSettle();
    },
  );
  testWidgets('correction requires a paired set of company-local times', (
    tester,
  ) async {
    final repo = TestAttendance();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AttendanceEditDialog(
            repository: repo,
            company: 'a',
            employee: 'e',
            date: '2026-11-16',
            timezone: 'Asia/Kolkata',
            record: AttendanceRecord({}),
            correction: true,
          ),
        ),
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Reason'),
      'Forgot check out',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Check-in (YYYY-MM-DD HH:MM)'),
      '2026-11-16 09:00',
    );
    await tester.tap(find.text('Submit request'));
    await tester.pump();
    expect(repo.calls, isEmpty);
    expect(find.text('Enter both times, or leave both empty.'), findsWidgets);
  });
  testWidgets(
    'attendance uses server date and sends literal search and branch filters',
    (tester) async {
      final repo = TestAttendance();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttendanceScreen(repository: repo, membership: admin),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(repo.calls.first.$2['p_date'], isNull);
      expect(find.text('2026-11-17'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Demo %');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        repo.calls
            .where((c) => c.$1 == 'list_attendance_day')
            .last
            .$2['p_search'],
        'Demo %',
      );
      await tester.tap(find.text('All branches'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test branch').last);
      await tester.pumpAndSettle();
      expect(
        repo.calls
            .where((c) => c.$1 == 'list_attendance_day')
            .last
            .$2['p_branch_id'],
        'branch-a',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('policy rejects decimal minute values before saving', (
    tester,
  ) async {
    final repo = TestAttendance();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AttendanceSettingsScreen(repository: repo, membership: admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Expected working minutes per day'),
      '480.0',
    );
    await tester.ensureVisible(find.text('Save policy'));
    await tester.tap(find.text('Save policy'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.$1 == 'save_attendance_policy'), isEmpty);
    expect(find.textContaining('Enter a whole number'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Expected working minutes per day'),
      '480',
    );
    await tester.ensureVisible(find.text('Save policy'));
    await tester.tap(find.text('Save policy'));
    await tester.pumpAndSettle();
    expect(
      repo.calls
          .where((c) => c.$1 == 'save_attendance_policy')
          .single
          .$2['p_expected_version'],
      0,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('approval requires a reason and confirms the displayed request', (
    tester,
  ) async {
    final repo = TestAttendance();
    var decided = false;
    repo.handler = (name, params) async {
      if (name == 'decide_attendance_request') {
        decided = true;
        return <String, dynamic>{};
      }
      return decided
          ? <dynamic>[]
          : [
              {
                'id': 'request-a',
                'employee_name': 'Reviewed Employee',
                'employee_code': 'E9',
                'employee_id': 'e9',
                'work_date': '2026-11-16',
                'timezone': 'Asia/Kolkata',
                'kind': 'correction',
                'reason': 'Missed punch',
                'proposed_status': 'present',
                'proposed_in_local': '2026-11-16 09:00',
                'proposed_out_local': '2026-11-16 17:00',
                'record': {'status': 'unmarked', 'row_version': 1},
                'can_review': true,
                'can_cancel': false,
              },
            ];
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AttendanceApprovalsScreen(repository: repo, membership: admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Approve'));
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(
      repo.calls.where((c) => c.$1 == 'decide_attendance_request'),
      isEmpty,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Decision reason'),
      'Checked supervisor register',
    );
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    final call = repo.calls
        .where((c) => c.$1 == 'decide_attendance_request')
        .single
        .$2;
    expect(call['p_request_id'], 'request-a');
    expect(call['p_approve'], isTrue);
    expect(find.text('No requests'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('history uses calendar days across year and leap-day boundaries', () {
    expect(calendarDaysBefore('2026-01-05', 29), '2025-12-07');
    expect(calendarDaysBefore('2024-03-01', 1), '2024-02-29');
    expect(calendarDaysBefore('2026-11-17', 29), '2026-10-19');
  });
  testWidgets(
    'future hire date has a usable picker and cannot be marked early',
    (tester) async {
      final repo = TestAttendance();
      repo.employee['hire_date'] = '2026-12-01';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttendanceDetailScreen(
              repository: repo,
              membership: admin,
              employee: 'own-profile',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Mark attendance'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.widgetWithText(OutlinedButton, '2026-11-17'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  for (final role in AppRole.values) {
    testWidgets(
      '${role.label} attendance navigation and policy authorization',
      (tester) async {
        tester.view.physicalSize = const Size(420, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final auth = TestAuth(),
            workspace = TestWorkspace()
              ..available = [
                Membership(
                  id: 'm',
                  companyId: 'company-a',
                  companyName: 'Company A',
                  companyTimezone: 'Asia/Kolkata',
                  displayName: role.label,
                  role: role,
                  employeeId: 'own-profile',
                ),
              ];
        final attendance = TestAttendance();
        final session = SessionController(auth: auth, repository: workspace);
        addTearDown(auth.events.close);
        await tester.pumpWidget(
          WorkforceApp(
            session: session,
            attendance: attendance,
            location: TestLocation(),
          ),
        );
        await tester.pumpAndSettle();
        final router = GoRouter.of(
          tester.element(find.byTooltip('Account options')),
        );
        for (final path in [
          '/attendance',
          '/attendance/employee/own-profile?date=2026-11-16',
          '/attendance/approvals',
          '/geo',
          '/settings',
        ]) {
          router.go(path);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: path);
        }
        router.go('/attendance/settings');
        await tester.pumpAndSettle();
        expect(
          find.text('Attendance policy'),
          role == AppRole.admin ? findsOneWidget : findsNothing,
        );
        if (role != AppRole.admin) {
          expect(find.text('Welcome, ${role.label}'), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
