import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workforce_app/features/attendance/presentation/employee_attendance_summary.dart';
import 'package:workforce_app/features/attendance/presentation/attendance_settings_screen.dart';
import 'support/attendance_fakes.dart';
import 'auth_and_access_test.dart' show admin, manager;
import 'manual_attendance_test.dart' show employee;

void main() {
  for (final state in [
    'ready',
    'old backend',
    'policy disabled',
    'inactive branch',
    'manual open',
  ]) {
    testWidgets('Employee today summary explains availability: $state', (
      tester,
    ) async {
      final repo = TestAttendance();
      final data = Map<String, dynamic>.from(await repo.self('company-a'));
      data['record'] = {
        'status': 'present',
        'worked_minutes': 240,
        'punch_in_local': '2026-11-17 09:00',
        'punch_out_local': '2026-11-17 13:00',
      };
      data['last_request'] = {'status': 'approved'};
      if (state == 'old backend') data.remove('manual_session');
      if (state == 'policy disabled') {
        (data['settings'] as Map)['policy']['manual_enabled'] = false;
      }
      if (state == 'inactive branch') {
        (data['settings'] as Map)['branches'][0]['is_active'] = false;
      }
      if (state == 'manual open') {
        data['manual_session'] = {'id': 'open', 'closed_at': null};
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: EmployeeAttendanceSummary(data: data),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Working hours: 4h 0m'), findsOneWidget);
      expect(find.text('Latest request: approved'), findsOneWidget);
      expect(find.text('History / Request Correction'), findsOneWidget);
      final manual = tester.widget<OutlinedButton>(
        find.widgetWithText(
          OutlinedButton,
          state == 'manual open' ? 'Manual Check Out' : 'Manual details',
        ),
      );
      expect(
        manual.onPressed == null,
        state == 'old backend' || state == 'policy disabled',
      );
      final gps = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'GPS details'),
      );
      expect(
        gps.onPressed == null,
        state == 'inactive branch' || state == 'manual open',
      );
      if (state == 'old backend') {
        expect(
          find.textContaining('not enabled in this workspace'),
          findsOneWidget,
        );
      }
      if (state == 'policy disabled') {
        expect(find.textContaining('policy has disabled'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'Admin manual policy uses its own versioned command and preserves GPS settings',
    (tester) async {
      final repo = TestAttendance(), base = TestAttendance();
      var enabled = false;
      repo.handler = (name, values) async {
        if (name == 'save_manual_attendance_policy') {
          enabled = values['p_enabled'] as bool;
          return <String, dynamic>{};
        }
        final data = Map<String, dynamic>.from(await base.invoke(name, values));
        data['policy'] = {
          'row_version': 7,
          'gps_enabled': true,
          'manual_enabled': enabled,
          'expected_minutes': 480,
          'max_session_minutes': 1440,
          'max_accuracy_m': 100,
        };
        return data;
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttendanceSettingsScreen(repository: repo, membership: admin),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Allow manual punch requests'));
      await tester.tap(find.text('Allow manual punch requests'));
      await tester.pump();
      await tester.ensureVisible(find.text('Save manual policy'));
      await tester.tap(find.text('Save manual policy'));
      await tester.pumpAndSettle();
      final call = repo.calls
          .where((c) => c.$1 == 'save_manual_attendance_policy')
          .single
          .$2;
      expect(call['p_enabled'], true);
      expect(call['p_expected_version'], 7);
      expect(call.containsKey('p_gps_enabled'), false);
      expect(
        repo.calls.where((c) => c.$1 == 'save_attendance_policy'),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );
  for (final membership in [manager, employee]) {
    testWidgets('${membership.role.name} cannot configure manual attendance', (
      tester,
    ) async {
      final repo = TestAttendance();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttendanceSettingsScreen(
              repository: repo,
              membership: membership,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Only an administrator can change attendance settings.'),
        findsOneWidget,
      );
      expect(find.text('Save manual policy'), findsNothing);
      expect(find.text('Allow manual punch requests'), findsNothing);
      expect(repo.calls.where((call) => call.$1.startsWith('save_')), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'Admin old-backend settings explain unavailability without a save action',
    (tester) async {
      final repo = TestAttendance(), base = TestAttendance();
      repo.handler = (name, values) async {
        final data = Map<String, dynamic>.from(await base.invoke(name, values));
        data['policy'] = {'row_version': 1, 'gps_enabled': true};
        return data;
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttendanceSettingsScreen(repository: repo, membership: admin),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Manual attendance'));
      expect(
        find.text(
          'Manual punch requests are not enabled for this workspace yet.',
        ),
        findsOneWidget,
      );
      expect(find.text('Save manual policy'), findsNothing);
      expect(find.text('Allow manual punch requests'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
