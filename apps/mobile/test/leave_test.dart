import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workforce_app/core/widgets/workflow_command_dialog.dart';
import 'package:workforce_app/features/attendance/domain/attendance_models.dart';
import 'package:workforce_app/features/leave/domain/leave_repository.dart';
import 'package:workforce_app/features/leave/presentation/leave_screen.dart';
import 'package:workforce_app/features/leave/presentation/leave_application_dialog.dart';
import 'auth_and_access_test.dart' show admin, manager;

void main() {
  test('missing deployment is distinct from authorization failure', () async {
    final missing = LeaveRepository(
      (_, _) async => throw const PostgrestException(
        message: 'Missing RPC',
        code: 'PGRST202',
      ),
    );
    expect(
      (await missing.workspace('c', '2026-01-01', '2026-01-31'))['available'],
      false,
    );
    final forbidden = LeaveRepository(
      (_, _) async =>
          throw const PostgrestException(message: 'FORBIDDEN', code: '42501'),
    );
    await expectLater(
      forbidden.workspace('c', '2026-01-01', '2026-01-31'),
      throwsA(isA<PostgrestException>()),
    );
  });
  test('dates reject normalized invalid calendar dates', () {
    expect(validIsoDate('2026-02-30'), false);
    expect(validIsoDate('2028-02-29'), true);
    expect(validIsoDate('2026-2-1'), false);
  });
  test('approval sends server version and stable idempotency key', () async {
    Json? sent;
    final repo = LeaveRepository((n, v) async {
      expect(n, 'decide_leave_request');
      sent = v;
      return {'status': 'pending', 'current_step': 2};
    });
    final result = await repo.command('decide_leave_request', {
      'p_request_id': 'r',
      'p_expected_version': 1,
      'p_override': false,
      'p_approve': true,
    }, 'retry-key');
    expect(sent!['p_key'], 'retry-key');
    expect(sent!['p_expected_version'], 1);
    expect(result['current_step'], 2);
  });
  testWidgets(
    'undeployed backend shows no functional application or policy controls',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LeaveScreen(
              repository: LeaveRepository(
                (_, _) async => throw const PostgrestException(
                  message: 'Missing',
                  code: 'PGRST202',
                ),
              ),
              membership: admin,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Leave setup is pending'), findsOneWidget);
      expect(find.text('Add policy'), findsNothing);
      expect(find.text('Apply for leave'), findsNothing);
    },
  );
  testWidgets(
    'Manager sees server-scoped leave history without Admin policy controls',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LeaveScreen(
              repository: LeaveRepository(
                (_, _) async => {
                  'today': '2026-11-20',
                  'accounts': [],
                  'requests': [],
                  'employees': [],
                },
              ),
              membership: manager,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Leave policies and balances'), findsNothing);
      expect(find.text('Request status'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'leave application requires current server preview and invalidates it after date changes',
    (tester) async {
      final calls = <String>[];
      final repo = LeaveRepository((n, v) async {
        calls.add(n);
        expect(v['p_day_part'], 'full');
        return {
          'units': 0.5,
          'balance': {'available': 3.5},
          'policy': {'approval_route': 'admin'},
        };
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LeaveApplicationDialog(
              repository: repo,
              company: 'c',
              accounts: [
                {'id': 'a', 'name': 'Annual', 'cycle_start': '2026-01-01'},
              ],
              today: '2026-11-20',
              documentsReady: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      FilledButton button() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Submit request'),
      );
      expect(button().onPressed, isNull);
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annual | 2026-01-01').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).last,
        'Family appointment',
      );
      await tester.ensureVisible(find.text('Check duration and balance'));
      await tester.tap(find.text('Check duration and balance'));
      await tester.pumpAndSettle();
      expect(calls, ['preview_leave_request']);
      expect(button().onPressed, isNotNull);
      expect(find.textContaining('Requested: 0.5'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, '2026-11-21');
      await tester.pump();
      expect(button().onPressed, isNull);
    },
  );
}
