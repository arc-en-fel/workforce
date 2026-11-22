import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:workforce_app/app/workforce_app.dart';
import 'package:workforce_app/features/auth/application/session_controller.dart';
import 'package:workforce_app/features/attendance/presentation/manual_attendance_screen.dart';
import 'package:workforce_app/features/workspace/domain/models.dart';
import 'auth_and_access_test.dart' show TestAuth, TestWorkspace;
import 'support/attendance_fakes.dart';

const employee = Membership(
  id: 'employee-member',
  companyId: 'company-a',
  companyName: 'Test company',
  companyTimezone: 'Asia/Kolkata',
  displayName: 'Employee',
  role: AppRole.employee,
  employeeId: 'own-profile',
);

void main() {
  testWidgets(
    'manual punches validate reasons, retry safely and stay unmarked pending Admin approval',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = TestAttendance(), base = TestAttendance();
      var open = false, complete = false, timeout = true;
      repo.handler = (name, values) async {
        if (name == 'get_my_attendance') {
          final data = Map<String, dynamic>.from(
            await base.invoke(name, values),
          );
          data['manual_session'] = open || complete
              ? {
                  'id': 'manual',
                  'closed_at': complete ? '2026-11-18T09:00Z' : null,
                  'punch_in_local': '2026-11-18 09:00',
                  'punch_out_local': complete ? '2026-11-18 10:00' : null,
                  'request_status': complete ? 'pending' : null,
                }
              : null;
          data['pending'] = complete
              ? [
                  {'id': 'pending'},
                ]
              : [];
          return data;
        }
        if (name == 'manual_punch_attendance') {
          if (timeout) {
            timeout = false;
            throw TimeoutException('Unknown response');
          }
          if (values['p_kind'] == 'in') {
            open = true;
          } else {
            open = false;
            complete = true;
          }
          return <String, dynamic>{};
        }
        return base.invoke(name, values);
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManualAttendanceScreen(
              repository: repo,
              membership: employee,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Manual Check In'));
      await tester.tap(find.text('Manual Check In'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pump();
      expect(find.text('Enter at least 5 characters.'), findsOneWidget);
      expect(
        repo.calls.where((c) => c.$1 == 'manual_punch_attendance'),
        isEmpty,
      );
      await tester.enterText(
        find.byType(TextFormField),
        'Reason for manual attendance',
      );
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.textContaining('could not reach the server'), findsOneWidget);
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      final punches = repo.calls
          .where((c) => c.$1 == 'manual_punch_attendance')
          .toList();
      expect(punches[0].$2, punches[1].$2);
      expect(
        punches[0].$2.keys,
        unorderedEquals([
          'p_company_id',
          'p_kind',
          'p_reason',
          'p_idempotency_key',
        ]),
      );
      expect(
        find.text('Check-in captured; waiting for check-out'),
        findsOneWidget,
      );
      expect(find.text('Unmarked'), findsOneWidget);
      await tester.ensureVisible(find.text('Manual Check Out'));
      await tester.tap(find.text('Manual Check Out'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'Finished manual work session',
      );
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(
        repo.calls
            .where((c) => c.$1 == 'manual_punch_attendance')
            .last
            .$2['p_kind'],
        'out',
      );
      expect(find.text('Pending Admin approval'), findsOneWidget);
      expect(find.text('Unmarked'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Manual Check In'),
            )
            .onPressed,
        isNull,
      );
      expect(
        repo.calls.where(
          (c) => c.$1 == 'punch_attendance' || c.$1 == 'mark_attendance',
        ),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final state in [
    'backend unavailable',
    'policy disabled',
    'GPS open',
    'locked',
    'ineligible',
    'pending',
    'completed',
  ]) {
    testWidgets('manual screen prevents writes when $state', (tester) async {
      final repo = TestAttendance(), base = TestAttendance();
      repo.handler = (name, values) async {
        final data = Map<String, dynamic>.from(await base.invoke(name, values));
        if (state == 'policy disabled') {
          (data['settings'] as Map)['policy']['manual_enabled'] = false;
        }
        if (state == 'backend unavailable') data.remove('manual_session');
        if (state == 'GPS open') data['open_session'] = true;
        if (state == 'locked') {
          data['record'] = {'locked_at': '2026-11-18T09:00Z'};
        }
        if (state == 'ineligible') data['eligible'] = false;
        if (state == 'pending') {
          data['pending'] = [
            {'id': 'pending'},
          ];
        }
        if (state == 'completed') data['record'] = {'status': 'present'};
        return data;
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManualAttendanceScreen(
              repository: repo,
              membership: employee,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Manual Check In'),
            )
            .onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'logout removes an open manual punch dialog and prevents stale submission',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = TestAuth(),
          workspace = TestWorkspace()..available = [employee],
          attendance = TestAttendance();
      addTearDown(auth.events.close);
      final session = SessionController(auth: auth, repository: workspace);
      await tester.pumpWidget(
        WorkforceApp(
          session: session,
          attendance: attendance,
          location: TestLocation(),
        ),
      );
      await tester.pumpAndSettle();
      GoRouter.of(
        tester.element(find.byTooltip('Account options')),
      ).go('/attendance/manual');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Manual Check In'));
      await tester.tap(find.text('Manual Check In'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm'), findsOneWidget);
      await session.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Confirm'), findsNothing);
      expect(
        attendance.calls.where((c) => c.$1 == 'manual_punch_attendance'),
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
