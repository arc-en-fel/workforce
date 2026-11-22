import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:workforce_app/app/workforce_app.dart';
import 'package:workforce_app/features/attendance/domain/location_service.dart';
import 'package:workforce_app/features/attendance/presentation/geo_screen.dart';
import 'package:workforce_app/features/auth/application/session_controller.dart';
import 'auth_and_access_test.dart' show TestAuth, TestWorkspace;
import 'support/attendance_fakes.dart';

void main() {
  for (final outcome in [
    'granted',
    'denied',
    'revoked',
    'validation failed',
    'account changed',
  ]) {
    testWidgets(
      'permission resume preserves GPS and revalidates access: $outcome',
      (tester) async {
        tester.view.physicalSize = const Size(420, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final auth = TestAuth(),
            workspace = TestWorkspace(),
            attendance = TestAttendance();
        final fix = Completer<LocationFix>();
        final location = TestLocation()..handler = () => fix.future;
        final session = SessionController(auth: auth, repository: workspace);
        addTearDown(auth.events.close);
        await tester.pumpWidget(
          WorkforceApp(
            session: session,
            attendance: attendance,
            location: location,
          ),
        );
        await tester.pumpAndSettle();
        final router = GoRouter.of(
          tester.element(find.byTooltip('Account options')),
        );
        router.go('/geo');
        await tester.pumpAndSettle();
        final gpsState = tester.state(find.byType(GeoScreen));
        await tester.ensureVisible(find.text('Check in'));
        await tester.tap(find.text('Check in'));
        await tester.pump();
        expect(location.calls, 1);
        final membershipReads = workspace.calls
            .where((call) => call == 'memberships')
            .length;
        final validation = Completer<void>();
        auth.validationCompleter = validation;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        if (outcome == 'account changed') auth.identity = 'different-user';
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        await tester.pump();
        if (outcome == 'account changed') {
          expect(find.byType(GeoScreen), findsNothing);
        } else {
          // The permission activity must not destroy the capture or its error UI.
          expect(router.routeInformationProvider.value.uri.path, '/geo');
          expect(tester.state(find.byType(GeoScreen)), same(gpsState));
          expect(session.status, SessionStatus.ready);
        }
        if (outcome == 'revoked' || outcome == 'account changed') {
          workspace.available = [];
        }
        if (outcome == 'validation failed') {
          validation.completeError(Exception('Session invalid'));
        } else {
          validation.complete();
        }
        await tester.pumpAndSettle();
        if (outcome != 'validation failed') {
          expect(
            workspace.calls.where((call) => call == 'memberships').length,
            membershipReads + 1,
          );
        }
        if (outcome == 'granted' || outcome == 'denied') {
          expect(tester.state(find.byType(GeoScreen)), same(gpsState));
          if (outcome == 'denied') {
            fix.completeError(
              const LocationFailure('Location permission was not granted.'),
            );
          } else {
            fix.complete(const LocationFix(19, 72, 10));
          }
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, '/geo');
          expect(
            attendance.calls
                .where((call) => call.$1 == 'punch_attendance')
                .length,
            outcome == 'granted' ? 1 : 0,
          );
          if (outcome == 'denied') {
            expect(
              find.text('Location permission was not granted.'),
              findsOneWidget,
            );
          }
        } else {
          expect(find.byType(GeoScreen), findsNothing);
          expect(session.membership, isNull);
          fix.complete(const LocationFix(19, 72, 10));
          await tester.pumpAndSettle();
          expect(
            attendance.calls.where((call) => call.$1 == 'punch_attendance'),
            isEmpty,
          );
        }
        await tester.pumpWidget(const SizedBox());
        expect(tester.takeException(), isNull);
      },
    );
  }
}
