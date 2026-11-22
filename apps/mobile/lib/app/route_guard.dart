import '../features/auth/application/session_controller.dart';
import '../features/workspace/domain/models.dart';

String? routeRedirect({
  required String path,
  required SessionStatus status,
  required bool hasSession,
  required bool needsPasswordChange,
  AppRole? role,
}) {
  final isLogin = path == '/login' || path == '/forgot-password';
  if (!hasSession || status == SessionStatus.signedOut) {
    return isLogin ? null : '/login';
  }
  if (needsPasswordChange) {
    return path == '/set-password' ? null : '/set-password';
  }
  if (status != SessionStatus.ready || role == null) {
    return path == '/session' ? null : '/session';
  }
  if (isLogin || path == '/session' || path == '/auth/callback') return '/home';
  if (path == '/attendance/settings' ||
      path == '/branches' ||
      path == '/access' ||
      path == '/employees/new' ||
      path.endsWith('/edit')) {
    if (role != AppRole.admin) return '/home';
  }
  if (path.startsWith('/payroll') && role == AppRole.manager) return '/home';
  if (path == '/attendance/manual' && role != AppRole.employee) return '/home';
  if (role == AppRole.employee && path.startsWith('/employees')) {
    return '/profile';
  }
  return null;
}
