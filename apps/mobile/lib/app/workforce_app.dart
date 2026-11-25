import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../features/auth/application/session_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/password_screens.dart';
import '../features/auth/presentation/session_screen.dart';
import '../features/workspace/domain/models.dart';
import '../features/workspace/presentation/access_screen.dart';
import '../features/workspace/presentation/branches_screen.dart';
import '../features/workspace/presentation/dashboard_screen.dart';
import '../features/workspace/presentation/employee_detail_screen.dart';
import '../features/workspace/presentation/employee_form_screen.dart';
import '../features/workspace/presentation/employee_list_screen.dart';
import '../features/workspace/presentation/profile_screen.dart';
import '../features/attendance/domain/attendance_repository.dart';
import '../features/attendance/domain/location_service.dart';
import '../features/attendance/data/device_location_service.dart';
import '../features/attendance/presentation/attendance_screen.dart';
import '../features/attendance/presentation/attendance_detail_screen.dart';
import '../features/attendance/presentation/attendance_approvals_screen.dart';
import '../features/attendance/presentation/attendance_settings_screen.dart';
import '../features/attendance/presentation/geo_screen.dart';
import '../features/attendance/presentation/manual_attendance_screen.dart';
import '../features/leave/domain/leave_repository.dart';
import '../features/leave/presentation/leave_screen.dart';
import '../features/payroll/domain/payroll_repository.dart';
import '../features/payroll/presentation/payroll_screen.dart';
import '../services/advances_service.dart';
import '../services/loans_service.dart';
import '../features/advances/presentation/request_advance_screen.dart';
import '../features/advances/presentation/my_advances_screen.dart';
import '../features/advances/presentation/advances_list_screen.dart';
import '../features/loans/presentation/apply_loan_screen.dart';
import '../features/loans/presentation/my_loans_screen.dart';
import '../features/loans/presentation/loans_list_screen.dart';
import '../features/expenses/presentation/screens/submit_expense_screen.dart';
import '../features/expenses/presentation/screens/my_expenses_screen.dart';
import '../features/expenses/presentation/screens/expense_review_screen.dart';
import '../features/notifications/presentation/screens/screens.dart';
import '../features/notifications/data/services/notification_service.dart';
import 'settings_screen.dart';
import 'route_guard.dart';
import 'theme.dart';
import 'workspace_shell.dart';

class WorkforceApp extends StatefulWidget {
  const WorkforceApp({
    super.key,
    required this.session,
    required this.attendance,
    this.location,
    this.leave,
    this.payroll,
  });
  final SessionController session;
  final AttendanceRepository attendance;
  final LocationService? location;
  final LeaveRepository? leave;
  final PayrollRepository? payroll;
  @override
  State<WorkforceApp> createState() => _WorkforceAppState();
}

class _WorkforceAppState extends State<WorkforceApp>
    with WidgetsBindingObserver {
  late final GoRouter _router;
  late final LocationService _location;
  Timer? _accessTimer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final session = widget.session;
    _location = widget.location ?? DeviceLocationService();
    Widget scoped(Widget Function(Membership) builder) =>
        session.membership == null
        ? SessionScreen(session: session)
        : builder(session.membership!);
    _router = GoRouter(
      initialLocation: '/home',
      overridePlatformDefaultLocation: true,
      refreshListenable: session,
      redirect: (_, state) => routeRedirect(
        path: state.uri.path,
        status: session.status,
        hasSession: session.auth.hasSession,
        needsPasswordChange: session.needsPasswordChange,
        role: session.membership?.role,
      ),
      routes: [
        GoRoute(
          path: '/login',
          builder: (_, _) => LoginScreen(session: session),
        ),
        GoRoute(
          path: '/forgot-password',
          builder: (_, _) => ForgotPasswordScreen(session: session),
        ),
        GoRoute(
          path: '/set-password',
          builder: (_, _) => SetPasswordScreen(
            key: ValueKey(session.auth.userId),
            session: session,
          ),
        ),
        GoRoute(
          path: '/session',
          builder: (_, _) => SessionScreen(session: session),
        ),
        GoRoute(
          path: '/auth/callback',
          builder: (_, _) => SessionScreen(session: session),
        ),
        ShellRoute(
          builder: (_, state, child) => scoped(
            (membership) => WorkspaceShell(
              key: ValueKey('${membership.id}:${membership.role.name}'),
              session: session,
              location: state.uri.path,
              child: child,
            ),
          ),
          routes: [
            GoRoute(
              path: '/payroll',
              builder: (_, _) => scoped(
                (m) => PayrollScreen(
                  key: ValueKey('payroll:${m.id}:${m.role.name}'),
                  repository:
                      widget.payroll ??
                      PayrollRepository(widget.attendance.invoke),
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/advances',
              builder: (_, _) => scoped(
                (m) => AdvancesListScreen(
                  key: ValueKey('advances:${m.id}:${m.role.name}'),
                  membership: m,
                  advancesService: AdvancesService(
                    supabase: Supabase.instance.client,
                    companyId: m.companyId,
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/advances/request',
              builder: (_, _) => scoped(
                (m) => RequestAdvanceScreen(
                  key: ValueKey('request-advance:${m.id}'),
                  membership: m,
                  advancesService: AdvancesService(
                    supabase: Supabase.instance.client,
                    companyId: m.companyId,
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/my-advances',
              builder: (_, _) => scoped(
                (m) => MyAdvancesScreen(
                  key: ValueKey('my-advances:${m.id}'),
                  membership: m,
                  advancesService: AdvancesService(
                    supabase: Supabase.instance.client,
                    companyId: m.companyId,
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/loans',
              builder: (_, _) => scoped(
                (m) => LoansListScreen(
                  key: ValueKey('loans:${m.id}:${m.role.name}'),
                  membership: m,
                  loansService: LoansService(
                    supabase: Supabase.instance.client,
                    companyId: m.companyId,
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/loans/apply',
              builder: (_, _) => scoped(
                (m) => ApplyLoanScreen(
                  key: ValueKey('apply-loan:${m.id}'),
                  membership: m,
                  loansService: LoansService(
                    supabase: Supabase.instance.client,
                    companyId: m.companyId,
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/my-loans',
              builder: (_, _) => scoped(
                (m) => MyLoansScreen(
                  key: ValueKey('my-loans:${m.id}'),
                  membership: m,
                  loansService: LoansService(
                    supabase: Supabase.instance.client,
                    companyId: m.companyId,
                  ),
                ),
              ),
            ),
            GoRoute(
              path: '/leave',
              builder: (_, _) => scoped(
                (m) => LeaveScreen(
                  key: ValueKey('leave:${m.id}:${m.role.name}'),
                  repository:
                      widget.leave ?? LeaveRepository(widget.attendance.invoke),
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/attendance',
              builder: (_, _) => scoped(
                (m) => AttendanceScreen(
                  key: ValueKey('attendance:${m.id}:${m.role.name}'),
                  repository: widget.attendance,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/attendance/manual',
              builder: (_, _) => scoped(
                (m) => ManualAttendanceScreen(
                  key: ValueKey('manual:${m.id}:${m.role.name}'),
                  repository: widget.attendance,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/attendance/approvals',
              builder: (_, _) => scoped(
                (m) => AttendanceApprovalsScreen(
                  key: ValueKey('approvals:${m.id}:${m.role.name}'),
                  repository: widget.attendance,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/attendance/settings',
              builder: (_, _) => scoped(
                (m) => AttendanceSettingsScreen(
                  key: ValueKey('policy:${m.id}'),
                  repository: widget.attendance,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/attendance/employee/:id',
              builder: (_, state) => scoped(
                (m) => AttendanceDetailScreen(
                  key: ValueKey(
                    'detail:${m.id}:${state.pathParameters['id']}:${state.uri.queryParameters['date']}',
                  ),
                  repository: widget.attendance,
                  membership: m,
                  employee: state.pathParameters['id']!,
                  date: state.uri.queryParameters['date'],
                ),
              ),
            ),
            GoRoute(
              path: '/geo',
              builder: (_, _) => scoped(
                (m) => GeoScreen(
                  key: ValueKey('geo:${m.id}:${m.role.name}'),
                  repository: widget.attendance,
                  location: _location,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/settings',
              builder: (_, _) => scoped((m) => SettingsScreen(membership: m)),
            ),
            GoRoute(
              path: '/home',
              builder: (_, _) => scoped(
                (m) => DashboardScreen(
                  attendance: widget.attendance,
                  repository: session.repository,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/employees',
              builder: (_, _) => scoped(
                (m) => EmployeeListScreen(
                  repository: session.repository,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/employees/new',
              builder: (_, _) => scoped(
                (m) => EmployeeFormScreen(
                  repository: session.repository,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/employees/:id/edit',
              builder: (_, state) => scoped(
                (m) => EmployeeFormScreen(
                  repository: session.repository,
                  membership: m,
                  employeeId: state.pathParameters['id']!,
                ),
              ),
            ),
            GoRoute(
              path: '/employees/:id',
              builder: (_, state) => scoped(
                (m) => EmployeeDetailScreen(
                  repository: session.repository,
                  membership: m,
                  employeeId: state.pathParameters['id']!,
                ),
              ),
            ),
            GoRoute(
              path: '/branches',
              builder: (_, _) => scoped(
                (m) => BranchesScreen(
                  repository: session.repository,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/access',
              builder: (_, _) => scoped(
                (m) =>
                    AccessScreen(repository: session.repository, membership: m),
              ),
            ),
            GoRoute(
              path: '/profile',
              builder: (_, _) => scoped(
                (m) => ProfileScreen(
                  repository: session.repository,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/expenses',
              builder: (_, _) => scoped(
                (m) => MyExpensesScreen(
                  key: ValueKey('expenses:${m.id}'),
                  companyId: m.companyId,
                  employeeId: m.id,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/expenses/submit',
              builder: (_, _) => scoped(
                (m) => SubmitExpenseScreen(
                  key: ValueKey('submit-expense:${m.id}'),
                  companyId: m.companyId,
                  employeeId: m.id,
                ),
              ),
            ),
            GoRoute(
              path: '/expenses/review',
              builder: (_, _) => scoped(
                (m) => ExpenseReviewScreen(
                  key: ValueKey('review-expenses:${m.id}'),
                  companyId: m.companyId,
                  membership: m,
                ),
              ),
            ),
            GoRoute(
              path: '/notifications',
              builder: (_, _) => scoped(
                (m) => NotificationCenterScreen(
                  key: ValueKey('notifications:${m.id}'),
                  companyId: m.companyId,
                  membership: m,
                  service: NotificationService(Supabase.instance.client),
                ),
              ),
            ),
            GoRoute(
              path: '/notifications/history',
              builder: (_, _) => scoped(
                (m) => NotificationHistoryScreen(
                  key: ValueKey('notifications-history:${m.id}'),
                  companyId: m.companyId,
                  membership: m,
                  service: NotificationService(Supabase.instance.client),
                ),
              ),
            ),
            GoRoute(
              path: '/notifications/preferences',
              builder: (_, _) => scoped(
                (m) => NotificationPreferencesScreen(
                  key: ValueKey('notifications-preferences:${m.id}'),
                  membership: m,
                ),
              ),
            ),
          ],
        ),
      ],
      errorBuilder: (context, _) => Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('This page is unavailable.'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => context.go('/home'),
                child: const Text('Open workspace'),
              ),
            ],
          ),
        ),
      ),
    );
    unawaited(session.start());
    _accessTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          session.auth.hasSession) {
        unawaited(session.refresh(showLoading: false));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.session.auth.hasSession) {
      // Permission dialogs also resume the app. Keep the mounted screen and
      // pending capture while revalidating an unchanged, ready session. Identity
      // changes, revoked access and validation failures still clear/redirect it.
      unawaited(
        widget.session.refresh(
          showLoading: widget.session.status != SessionStatus.ready,
        ),
      );
    }
  }

  @override
  void dispose() {
    _accessTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    widget.session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Workforce',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    routerConfig: _router,
  );
}
