import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'features/attendance/data/supabase_attendance_repository.dart';
import 'features/leave/domain/leave_repository.dart';
import 'features/payroll/domain/payroll_repository.dart';
import 'app/environment.dart';
import 'app/theme.dart';
import 'app/workforce_app.dart';
import 'core/security/secure_session_storage.dart';
import 'features/auth/application/session_controller.dart';
import 'features/auth/data/supabase_auth_repository.dart';
import 'features/auth/presentation/auth_frame.dart';
import 'features/workspace/data/supabase_workforce_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final environment = AppEnvironment.fromDefines();
  final configurationError = environment.validate(isRelease: kReleaseMode);
  if (configurationError != null) {
    runApp(StartupMessage(message: configurationError));
    return;
  }
  try {
    final namespace = Uri.parse(environment.supabaseUrl).host;
    await Supabase.initialize(
      url: environment.supabaseUrl,
      publishableKey: environment.publishableKey,
      authOptions: FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        localStorage: SecureSessionStorage(namespace),
        pkceAsyncStorage: SecurePkceStorage(namespace),
        detectSessionInUriPredicate: environment.isAuthCallback,
      ),
    );
    final client = Supabase.instance.client;
    runApp(
      WorkforceApp(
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
      ),
    );
  } on Object {
    runApp(
      const StartupMessage(
        message:
            'Secure sign-in could not start. Close and reopen the app. If the problem continues, contact your administrator.',
      ),
    );
  }
}

class StartupMessage extends StatelessWidget {
  const StartupMessage({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    home: AuthFrame(
      title: 'Workspace setup',
      subtitle: message,
      child: const Text(
        'Contact your company administrator to finish connecting this installation.',
      ),
    ),
  );
}
