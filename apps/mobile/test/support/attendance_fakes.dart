import 'package:workforce_app/features/attendance/domain/attendance_models.dart';
import 'package:workforce_app/features/attendance/domain/attendance_repository.dart';
import 'package:workforce_app/features/attendance/domain/location_service.dart';

class TestAttendance extends AttendanceRepository {
  final calls = <(String, Json)>[];
  Future<dynamic> Function(String, Json)? handler;
  final Json employee = {
    'id': 'own-profile',
    'company_id': 'company-a',
    'employee_code': 'E001',
    'full_name': 'Attendance Tester',
    'hire_date': '2026-01-01',
    'status': 'active',
    'branch_id': 'branch-a',
    'branch_name': 'Test branch',
  };
  @override
  Future<dynamic> invoke(String function, Json parameters) async {
    calls.add((function, Map.of(parameters)));
    if (handler != null) return handler!(function, parameters);
    return switch (function) {
      'list_attendance_day' => {
        'date': parameters['p_date'] ?? '2026-11-17',
        'timezone': 'Asia/Kolkata',
        'total': 1,
        'pending_total': 0,
        'summary': {
          'present': 0,
          'absent': 0,
          'half_day': 0,
          'unmarked': 1,
          'leave': null,
          'punch_ins': 0,
          'punch_outs': 0,
          'pending': 0,
          'overtime_minutes': 0,
        },
        'items': [
          {
            'id': 'own-profile',
            'full_name': 'Attendance Tester',
            'employee_code': 'E001',
            'branch_name': 'Test branch',
            'attendance_status': 'unmarked',
            'record': <String, dynamic>{},
          },
        ],
      },
      'get_attendance_settings' => {
        'company_today': '2026-11-17',
        'timezone': 'Asia/Kolkata',
        'policy': null,
        'workplaces': [],
        'branches': [
          {'id': 'branch-a', 'name': 'Test branch', 'is_active': true},
        ],
      },
      'get_attendance_detail' => {
        'employee': employee,
        'date': parameters['p_date'],
        'record': <String, dynamic>{},
        'sessions': [],
        'requests': [],
        'gps_events': [],
      },
      'get_attendance_history' => {
        'employee': employee,
        'timezone': 'Asia/Kolkata',
        'items': [],
      },
      'list_attendance_requests' => <dynamic>[],
      'get_my_attendance' => {
        'eligible': true,
        'employee': employee,
        'record': <String, dynamic>{},
        'open_session': false,
        'manual_session': null,
        'pending': [],
        'settings': {
          'company_today': '2026-11-17',
          'timezone': 'Asia/Kolkata',
          'policy': {'gps_enabled': true, 'manual_enabled': true},
          'branches': [
            {'id': 'branch-a', 'is_active': true},
          ],
          'workplaces': [
            {'branch_id': 'branch-a', 'is_active': true},
          ],
        },
      },
      'punch_attendance' => {'pending_review': false},
      _ => <String, dynamic>{},
    };
  }
}

class TestLocation implements LocationService {
  int calls = 0;
  Future<LocationFix> Function()? handler;
  @override
  Future<LocationFix> current() async {
    calls++;
    return handler == null ? const LocationFix(19, 72, 10) : handler!();
  }
}
