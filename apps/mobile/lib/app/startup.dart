import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/security/secure_session_storage.dart';
import '../features/attendance/data/supabase_attendance_repository.dart';
import '../features/auth/application/session_controller.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/presentation/auth_frame.dart';
import '../features/leave/domain/leave_repository.dart';
import '../features/payroll/domain/payroll_repository.dart';
import '../features/workspace/data/supabase_workforce_repository.dart';
import 'environment.dart';
import 'theme.dart';
import 'workforce_app.dart';

/// Records the exception type and source locations, never exception messages,
/// which can contain URLs, credentials, stored sessions or personal data.
void reportStartupFailure(Object error, StackTrace stackTrace) {
  debugPrint('Workforce startup failed (${error.runtimeType}).');
  final locations = RegExp(
    r'(?:package:[a-zA-Z0-9_./-]+\.dart|dart:[a-zA-Z0-9_./-]+):\d+(?::\d+)?',
  ).allMatches(stackTrace.toString()).map((match) => match.group(0)!).take(12);
  for (final location in locations) {
    debugPrint('  at $location');
  }
}

Future<Widget> initializeWorkforce(AppEnvironment environment) async {
  try {
    final namespace = Uri.parse(environment.supabaseUrl).host;
    final supabase = await Supabase.initialize(
      url: environment.supabaseUrl,
      publishableKey: environment.publishableKey,
      // SDK debug logs can contain authentication error payloads. Our startup
      // diagnostics retain source locations without those payloads.
      debug: false,
      authOptions: FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        localStorage: SecureSessionStorage(namespace),
        pkceAsyncStorage: SecurePkceStorage(namespace),
        detectSessionInUriPredicate: environment.isAuthCallback,
      ),
    );
    final client = supabase.client;
    return WorkforceApp(
      attendance: SupabaseAttendanceRepository(client),
      leave: SupabaseLeaveRepository(client),
      payroll: SupabasePayrollRepository(client),
      session: SessionController(
        auth: SupabaseAuthRepository(
          client,
          redirectUrl: environment.authRedirectUrl,
        ),
        repository: SupabaseWorkforceRepository(client),
      ),
    );
  } on Object catch (error, stackTrace) {
    // Supabase marks its singleton initialized before awaiting secure storage.
    // Release that partial client so retry actually repeats initialization.
    // dispose() does not sign out or remove persisted sessions.
    Supabase? partial;
    try {
      partial = Supabase.instance;
    } on AssertionError {
      // Initialization failed before the SDK published its singleton.
    }
    if (partial?.isInitialized == true) {
      try {
        await partial!.dispose();
      } on Object catch (cleanupError, cleanupStack) {
        reportStartupFailure(cleanupError, cleanupStack);
      }
    }
    Error.throwWithStackTrace(error, stackTrace);
  }
}

class StartupApp extends StatefulWidget {
  const StartupApp({
    super.key,
    required this.environment,
    this.initialize = initializeWorkforce,
    this.reportFailure = reportStartupFailure,
  });

  final AppEnvironment environment;
  final Future<Widget> Function(AppEnvironment) initialize;
  final void Function(Object, StackTrace) reportFailure;

  @override
  State<StartupApp> createState() => _StartupAppState();
}

class _StartupAppState extends State<StartupApp> {
  String? _configurationError;
  bool _busy = false;
  Widget? _application;

  @override
  void initState() {
    super.initState();
    _configurationError = widget.environment.validate(isRelease: kReleaseMode);
    if (_configurationError == null) {
      unawaited(_start());
    } else {
      // Validation messages are fixed application text, not configuration values.
      debugPrint('Workforce configuration: $_configurationError');
    }
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final application = await widget.initialize(widget.environment);
      if (mounted) setState(() => _application = application);
    } on Object catch (error, stackTrace) {
      widget.reportFailure(error, stackTrace);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_application != null) return _application!;
    final needsConfiguration = _configurationError != null;
    return MaterialApp(
      title: 'Workforce',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: AuthFrame(
        title: needsConfiguration
            ? 'Workspace setup'
            : _busy
            ? 'Starting Workforce'
            : 'Unable to open Workforce',
        subtitle: needsConfiguration
            ? 'This installation is not connected to your company.'
            : _busy
            ? 'Preparing secure sign-in...'
            : 'Secure sign-in could not start. Check your connection and try again. If this continues, contact your company administrator.',
        child: needsConfiguration
            ? const Text(
                'Ask your company administrator for a configured copy of Workforce.',
              )
            : _busy
            ? const Center(child: CircularProgressIndicator())
            : FilledButton(onPressed: _start, child: const Text('Try again')),
      ),
    );
  }
}
