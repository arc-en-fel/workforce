import 'support/attendance_fakes.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:workforce_app/app/environment.dart';
import 'package:workforce_app/app/route_guard.dart';
import 'package:workforce_app/app/theme.dart';
import 'package:workforce_app/app/workforce_app.dart';
import 'package:workforce_app/features/auth/application/session_controller.dart';
import 'package:workforce_app/features/auth/domain/auth_repository.dart';
import 'package:workforce_app/features/auth/presentation/login_screen.dart';
import 'package:workforce_app/features/auth/presentation/password_screens.dart';
import 'package:workforce_app/features/auth/presentation/session_screen.dart';
import 'package:workforce_app/features/workspace/domain/models.dart';
import 'package:workforce_app/features/workspace/domain/workforce_repository.dart';

const admin = Membership(
  id: 'membership-a',
  companyId: 'company-a',
  companyName: 'Company A',
  companyTimezone: 'UTC',
  displayName: 'Admin',
  role: AppRole.admin,
);
const manager = Membership(
  id: 'membership-a',
  companyId: 'company-a',
  companyName: 'Company A',
  companyTimezone: 'UTC',
  displayName: 'Manager',
  role: AppRole.manager,
);

class TestAuth extends AuthRepository {
  final events = StreamController<AuthSignal>.broadcast(sync: true);
  bool signedIn = true;
  String identity = 'user-a';
  Completer<void>? loginCompleter;
  Completer<void>? validationCompleter;
  Completer<void>? passwordCompleter;
  int loginCalls = 0;
  bool failRemoteSignOut = false;
  bool requirePasswordVerification = false;
  int verificationRequests = 0;
  String? savedNonce;
  @override
  Stream<AuthSignal> get changes => events.stream;
  @override
  bool get hasSession => signedIn;
  @override
  String? get userId => signedIn ? identity : null;
  @override
  String? get email => signedIn ? 'person@example.com' : null;
  @override
  Future<void> validateSession() async {
    await validationCompleter?.future;
  }

  @override
  Future<void> signIn(String email, String password) async {
    loginCalls++;
    await loginCompleter?.future;
    signedIn = true;
    events.add(AuthSignal.signedIn);
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
    events.add(AuthSignal.signedOut);
    if (failRemoteSignOut) {
      throw TimeoutException('Remote revocation unavailable');
    }
  }

  @override
  Future<void> requestPasswordReset(String email) async {}
  @override
  Future<void> requestPasswordChangeVerification() async {
    verificationRequests++;
  }

  @override
  Future<void> updatePassword(String password, {String? nonce}) async {
    await passwordCompleter?.future;
    if (requirePasswordVerification && nonce == null) {
      throw PasswordVerificationRequired();
    }
    savedNonce = nonce;
  }
}

class TestWorkspace extends WorkforceRepository {
  List<Membership> available = [admin];
  Completer<List<Membership>>? membershipCompleter;
  final calls = <String>[];
  @override
  Future<void> acceptInvitations() async {
    calls.add('accept');
  }

  @override
  Future<List<Membership>> memberships() async {
    calls.add('memberships');
    return membershipCompleter == null
        ? available
        : await membershipCompleter!.future;
  }

  @override
  Future<void> completePasswordSetup() async {
    calls.add('password');
    available = available
        .map(
          (m) => Membership(
            id: m.id,
            companyId: m.companyId,
            companyName: m.companyName,
            companyTimezone: m.companyTimezone,
            displayName: m.displayName,
            role: m.role,
            employeeId: m.employeeId,
          ),
        )
        .toList();
  }

  @override
  Future<DashboardData> dashboard(String companyId) async =>
      const DashboardData(
        totalEmployees: 0,
        activeEmployees: 0,
        inactiveEmployees: 0,
        recentEmployees: [],
      );

  @override
  Future<Employee> employee(String employeeId) async {
    calls.add('employee:$employeeId');
    return Employee(
      id: employeeId,
      companyId: 'company-a',
      employeeCode: 'EMP-UI',
      fullName: 'Employee Profile',
      employmentType: 'regular',
      hireDate: DateTime(2026, 1, 1),
      status: 'active',
      rowVersion: 1,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Configuration security', () {
    const publicEnvironment = AppEnvironment(
      supabaseUrl: 'https://project.supabase.co',
      publishableKey: 'sb_publishable_example',
    );
    test('requires configuration and rejects privileged credentials', () {
      expect(
        const AppEnvironment(
          supabaseUrl: '',
          publishableKey: '',
        ).validate(isRelease: true),
        isNotNull,
      );
      expect(
        const AppEnvironment(
          supabaseUrl: 'https://YOUR_PROJECT.supabase.co',
          publishableKey: 'sb_publishable_example',
        ).validate(isRelease: true),
        isNotNull,
      );
      expect(
        const AppEnvironment(
          supabaseUrl: 'https://project.supabase.co',
          publishableKey: 'sb_secret_example',
        ).validate(isRelease: true),
        isNotNull,
      );
      final claims = base64Url.encode(
        utf8.encode(jsonEncode({'role': 'service_role'})),
      );
      expect(
        AppEnvironment(
          supabaseUrl: 'https://project.supabase.co',
          publishableKey: 'header.$claims.signature',
        ).validate(isRelease: true),
        isNotNull,
      );
      expect(publicEnvironment.validate(isRelease: true), isNull);
    });
    test('limits callbacks to the configured scheme, host and path', () {
      expect(
        publicEnvironment.isAuthCallback(
          Uri.parse('com.example.workforce://auth/callback?code=one'),
        ),
        isTrue,
      );
      expect(
        publicEnvironment.isAuthCallback(
          Uri.parse('other://auth/callback?code=one'),
        ),
        isFalse,
      );
      expect(
        publicEnvironment.isAuthCallback(
          Uri.parse('com.example.workforce://attacker/callback?code=one'),
        ),
        isFalse,
      );
      expect(
        publicEnvironment.isAuthCallback(
          Uri.parse('com.example.workforce://auth/other?code=one'),
        ),
        isFalse,
      );
    });
    test('release rejects unencrypted backend connections', () {
      const local = AppEnvironment(
        supabaseUrl: 'http://127.0.0.1:54321',
        publishableKey: 'sb_publishable_example',
      );
      expect(local.validate(isRelease: true), isNotNull);
      expect(local.validate(isRelease: false), isNull);
    });
  });

  group('Route authorization', () {
    String? redirect(String path, AppRole role) => routeRedirect(
      path: path,
      role: role,
      status: SessionStatus.ready,
      hasSession: true,
      needsPasswordChange: false,
    );
    test('managers and employees cannot open administrative URLs', () {
      for (final path in [
        '/employees/new',
        '/employees/one/edit',
        '/branches',
        '/access',
      ]) {
        expect(redirect(path, AppRole.manager), '/home');
        expect(redirect(path, AppRole.employee), '/home');
        expect(redirect(path, AppRole.admin), isNull);
      }
      expect(redirect('/employees/another', AppRole.employee), '/profile');
      expect(redirect('/employees', AppRole.manager), isNull);
    });
    test('revoked or unresolved access cannot enter a workspace', () {
      expect(
        routeRedirect(
          path: '/home',
          status: SessionStatus.noAccess,
          hasSession: true,
          needsPasswordChange: false,
        ),
        '/session',
      );
      expect(
        routeRedirect(
          path: '/home',
          status: SessionStatus.signedOut,
          hasSession: false,
          needsPasswordChange: false,
        ),
        '/login',
      );
      expect(
        routeRedirect(
          path: '/home',
          status: SessionStatus.ready,
          role: AppRole.admin,
          hasSession: true,
          needsPasswordChange: true,
        ),
        '/set-password',
      );
    });
    test('unknown roles are rejected instead of receiving a fallback role', () {
      expect(() => AppRole.parse('superuser'), throwsFormatException);
    });
  });

  group('Session lifecycle', () {
    late TestAuth auth;
    late TestWorkspace repository;
    late SessionController session;
    setUp(() {
      auth = TestAuth();
      repository = TestWorkspace();
      session = SessionController(auth: auth, repository: repository);
    });
    tearDown(() async {
      session.dispose();
      await auth.events.close();
    });
    test(
      'restores verified access and accepts invitations before reading roles',
      () async {
        await session.start();
        expect(repository.calls, ['accept', 'memberships']);
        expect(session.status, SessionStatus.ready);
        expect(session.membership?.role, AppRole.admin);
      },
    );
    test(
      'role changes and disabled membership replace cached access',
      () async {
        await session.start();
        repository.available = [manager];
        await session.refresh();
        expect(session.membership?.role, AppRole.manager);
        repository.available = [];
        await session.refresh();
        expect(session.status, SessionStatus.noAccess);
        expect(session.membership, isNull);
      },
    );
    test('logout discards a late in-flight membership response', () async {
      repository.membershipCompleter = Completer<List<Membership>>();
      final restoring = session.start();
      await Future<void>.delayed(Duration.zero);
      await session.signOut();
      repository.membershipCompleter!.complete([admin]);
      await restoring;
      expect(session.status, SessionStatus.signedOut);
      expect(session.memberships, isEmpty);
    });
    test(
      'local logout clears private UI even when remote revocation fails',
      () async {
        await session.start();
        auth.failRemoteSignOut = true;
        await expectLater(session.signOut(), throwsA(isA<TimeoutException>()));
        expect(session.status, SessionStatus.signedOut);
        expect(session.membership, isNull);
      },
    );
    test(
      'failed revalidation fails closed instead of displaying old access',
      () async {
        await session.start();
        repository.membershipCompleter = Completer<List<Membership>>();
        final refresh = session.refresh();
        await Future<void>.delayed(Duration.zero);
        repository.membershipCompleter!.completeError(
          TimeoutException('offline'),
        );
        await refresh;
        expect(session.status, SessionStatus.error);
        expect(session.membership, isNull);
      },
    );
    test(
      'password recovery enters setup and clears only after successful save',
      () async {
        await session.start();
        auth.events.add(AuthSignal.recovery);
        expect(session.needsPasswordChange, isTrue);
        await Future<void>.delayed(Duration.zero);
        await session.setPassword('unique passphrase here');
        expect(repository.calls, contains('password'));
        expect(session.needsPasswordChange, isFalse);
      },
    );
    test('password setup discards an older membership refresh', () async {
      await session.start();
      final stale = Completer<List<Membership>>();
      repository.membershipCompleter = stale;
      final olderRefresh = session.refresh(showLoading: false);
      await Future<void>.delayed(Duration.zero);
      repository.membershipCompleter = null;
      await session.setPassword('a new long passphrase');
      stale.complete([
        const Membership(
          id: 'membership-a',
          companyId: 'company-a',
          companyName: 'Company A',
          companyTimezone: 'UTC',
          displayName: 'Admin',
          role: AppRole.admin,
          mustSetPassword: true,
        ),
      ]);
      await olderRefresh;
      expect(session.status, SessionStatus.ready);
      expect(session.needsPasswordChange, isFalse);
    });
    test(
      'first account password setup does not grant company access',
      () async {
        repository.available = [];
        await session.start();
        expect(session.status, SessionStatus.noAccess);
        session.beginPasswordChange();
        expect(session.needsPasswordChange, isTrue);
        await session.setPassword('unit test passphrase only');
        expect(repository.calls, contains('password'));
        expect(session.needsPasswordChange, isFalse);
        expect(session.status, SessionStatus.noAccess);
        expect(session.membership, isNull);
        // Only a subsequent server-provided membership enables the workspace.
        repository.available = [admin];
        await session.refresh();
        expect(session.status, SessionStatus.ready);
        expect(session.membership?.role, AppRole.admin);
      },
    );
    test('sign-out clears and blocks explicit password setup', () async {
      repository.available = [];
      await session.start();
      session.beginPasswordChange();
      expect(session.needsPasswordChange, isTrue);
      await session.signOut();
      session.beginPasswordChange();
      expect(session.needsPasswordChange, isFalse);
      expect(session.status, SessionStatus.signedOut);
      expect(session.memberships, isEmpty);
    });
    test(
      'account replacement hides the previous workspace before validation',
      () async {
        await session.start();
        expect(session.membership?.role, AppRole.admin);
        auth.validationCompleter = Completer<void>();
        auth.identity = 'manager-user';
        repository.available = [manager];
        auth.events.add(AuthSignal.signedIn);
        expect(session.status, SessionStatus.loading);
        expect(session.membership, isNull);
        expect(session.memberships, isEmpty);
        auth.validationCompleter!.complete();
        await session.refresh();
        expect(session.membership?.role, AppRole.manager);
      },
    );
    test(
      'late previous-account response cannot replace the new membership',
      () async {
        await session.start();
        final oldRequest = Completer<List<Membership>>();
        repository.membershipCompleter = oldRequest;
        final refresh = session.refresh(showLoading: false);
        await Future<void>.delayed(Duration.zero);
        repository.membershipCompleter = null;
        repository.available = [manager];
        auth.identity = 'manager-user';
        auth.events.add(AuthSignal.signedIn);
        await session.refresh();
        oldRequest.complete([admin]);
        await refresh;
        expect(session.membership?.role, AppRole.manager);
      },
    );
    test(
      'password work from a previous account cannot complete onboarding for the next',
      () async {
        await session.start();
        auth.passwordCompleter = Completer<void>();
        final oldSave = session.setPassword('unit test passphrase only');
        auth.identity = 'manager-user';
        repository.available = [manager];
        auth.events.add(AuthSignal.signedIn);
        await session.refresh();
        auth.passwordCompleter!.complete();
        await oldSave;
        expect(repository.calls, isNot(contains('password')));
        expect(session.membership?.role, AppRole.manager);
      },
    );
    test('recovery state belongs only to the current identity', () async {
      await session.start();
      auth.events.add(AuthSignal.recovery);
      await session.refresh();
      expect(session.needsPasswordChange, isTrue);
      auth.identity = 'manager-user';
      repository.available = [manager];
      auth.events.add(AuthSignal.signedIn);
      await session.refresh();
      expect(session.needsPasswordChange, isFalse);
      expect(session.membership?.role, AppRole.manager);
    });
  });

  testWidgets(
    'real app routes Admin, Manager and Employee and clears each logout',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = TestAuth()..signedIn = false;
      final repository = TestWorkspace();
      final session = SessionController(auth: auth, repository: repository);
      addTearDown(auth.events.close);
      await tester.pumpWidget(
        WorkforceApp(session: session, attendance: TestAttendance()),
      );
      await tester.pumpAndSettle();
      for (final role in [
        AppRole.admin,
        AppRole.manager,
        AppRole.employee,
        AppRole.admin,
      ]) {
        auth.identity = 'user-${role.name}';
        repository.available = [
          Membership(
            id: 'member-${role.name}',
            companyId: 'company-a',
            companyName: 'Company A',
            companyTimezone: 'UTC',
            displayName: role.label,
            role: role,
            employeeId: role == AppRole.employee ? 'own-profile' : null,
          ),
        ];
        await tester.enterText(
          find.byKey(const Key('login_email')),
          '${role.name}@example.test',
        );
        await tester.enterText(
          find.byKey(const Key('login_password')),
          'UI test value only',
        );
        await tester.tap(find.byKey(const Key('login_submit')));
        await tester.pumpAndSettle();
        expect(find.text('${role.label} workspace'), findsOneWidget);
        expect(
          find.text('Access'),
          role == AppRole.admin ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('My team'),
          role == AppRole.manager ? findsOneWidget : findsNothing,
        );
        if (role == AppRole.employee) {
          expect(find.text('Employees'), findsNothing);
          expect(repository.calls, contains('employee:own-profile'));
        }
        if (role != AppRole.admin) {
          GoRouter.of(
            tester.element(find.byTooltip('Account options')),
          ).go('/access');
          await tester.pumpAndSettle();
          expect(find.text('User access'), findsNothing);
          expect(find.text('${role.label} workspace'), findsOneWidget);
        }
        await tester.tap(find.byTooltip('Account options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.byTooltip('Account options'), findsNothing);
        expect(session.memberships, isEmpty);
        expect(
          tester
              .widget<TextFormField>(find.byKey(const Key('login_password')))
              .controller!
              .text,
          isEmpty,
        );
      }
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  for (final role in [AppRole.manager, AppRole.employee]) {
    testWidgets(
      'invited ${role.label} completes password setup before its dashboard',
      (tester) async {
        tester.view.physicalSize = const Size(420, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final auth = TestAuth();
        final repository = TestWorkspace()
          ..available = [
            Membership(
              id: 'invited-member',
              companyId: 'company-a',
              companyName: 'Company A',
              companyTimezone: 'UTC',
              displayName: 'Invitee',
              role: role,
              mustSetPassword: true,
              employeeId: role == AppRole.employee ? 'own-profile' : null,
            ),
          ];
        final session = SessionController(auth: auth, repository: repository);
        addTearDown(auth.events.close);
        await tester.pumpWidget(
          WorkforceApp(session: session, attendance: TestAttendance()),
        );
        await tester.pumpAndSettle();
        expect(find.text('Choose your password'), findsOneWidget);
        expect(find.text('${role.label} workspace'), findsNothing);
        await tester.enterText(
          find.byKey(const Key('new_password')),
          'UI test value only',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Confirm password'),
          'UI test value only',
        );
        await tester.tap(find.text('Save password'));
        await tester.pumpAndSettle();
        expect(repository.calls, contains('password'));
        expect(find.text('${role.label} workspace'), findsOneWidget);
        expect(find.text('Access'), findsNothing);
        await tester.pumpWidget(const SizedBox());
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'account without membership can set password but not enter home',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = TestAuth();
      final repository = TestWorkspace()..available = [];
      final session = SessionController(auth: auth, repository: repository);
      addTearDown(session.dispose);
      addTearDown(auth.events.close);
      await session.start();
      final router = GoRouter(
        initialLocation: '/session',
        refreshListenable: session,
        redirect: (_, state) => routeRedirect(
          path: state.uri.path,
          status: session.status,
          hasSession: auth.hasSession,
          needsPasswordChange: session.needsPasswordChange,
          role: session.membership?.role,
        ),
        routes: [
          GoRoute(
            path: '/session',
            builder: (_, _) => SessionScreen(session: session),
          ),
          GoRoute(
            path: '/set-password',
            builder: (_, _) => SetPasswordScreen(session: session),
          ),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('Admin workspace')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(theme: buildAppTheme(), routerConfig: router),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set or change password'));
      await tester.pumpAndSettle();
      expect(find.text('Choose your password'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('new_password')),
        'unit test passphrase only',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm password'),
        'unit test passphrase only',
      );
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();
      expect(repository.calls, contains('password'));
      expect(find.text('Your account is ready'), findsOneWidget);
      expect(find.text('Admin workspace'), findsNothing);
      expect(session.membership, isNull);
      expect(session.status, SessionStatus.noAccess);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'password change requests verification and submits the received code',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final auth = TestAuth()..requirePasswordVerification = true;
      final repository = TestWorkspace();
      final session = SessionController(auth: auth, repository: repository);
      addTearDown(session.dispose);
      addTearDown(auth.events.close);
      await session.start();
      final router = GoRouter(
        initialLocation: '/set-password',
        routes: [
          GoRoute(
            path: '/set-password',
            builder: (_, _) => SetPasswordScreen(session: session),
          ),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('Workspace ready')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(theme: buildAppTheme(), routerConfig: router),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('new_password')),
        'a new long passphrase',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm password'),
        'a new long passphrase',
      );
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();
      expect(auth.verificationRequests, 1);
      expect(repository.calls, isNot(contains('password')));
      expect(
        find.byKey(const Key('password_verification_code')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('password_verification_code')),
        '123456',
      );
      await tester.ensureVisible(find.text('Save password'));
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();
      expect(auth.savedNonce, '123456');
      expect(repository.calls, contains('password'));
      expect(find.text('Workspace ready'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('login validates input and prevents duplicate submissions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final auth = TestAuth()..signedIn = false;
    final session = SessionController(auth: auth, repository: TestWorkspace());
    addTearDown(session.dispose);
    addTearDown(auth.events.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: LoginScreen(session: session),
      ),
    );
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pump();
    expect(auth.loginCalls, 0);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('login_email')),
      'person@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('login_password')),
      'a password',
    );
    auth.loginCompleter = Completer<void>();
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('login_submit')));
    expect(auth.loginCalls, 1);
    auth.loginCompleter!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
