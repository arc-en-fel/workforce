import 'attendance_models.dart';

abstract class AttendanceRepository {
  Future<dynamic> invoke(String function, Json parameters);
  Future<Json> settings(String company) async => object(
    await invoke('get_attendance_settings', {'p_company_id': company}),
  );
  Future<AttendanceDay> day(
    String company, {
    String? date,
    String search = '',
    String? branch,
    String status = 'all',
    int offset = 0,
  }) async => AttendanceDay(
    object(
      await invoke('list_attendance_day', {
        'p_company_id': company,
        'p_date': date,
        'p_search': search,
        'p_branch_id': branch,
        'p_status': status,
        'p_offset': offset,
        'p_limit': 50,
      }),
    ),
  );
  Future<Json> detail(String company, String employee, String date) async =>
      object(
        await invoke('get_attendance_detail', {
          'p_company_id': company,
          'p_employee_id': employee,
          'p_date': date,
        }),
      );
  Future<Json> history(
    String company,
    String employee,
    String from,
    String to,
  ) async => object(
    await invoke('get_attendance_history', {
      'p_company_id': company,
      'p_employee_id': employee,
      'p_from': from,
      'p_to': to,
    }),
  );
  Future<List<Json>> requests(String company, String status) async => objects(
    await invoke('list_attendance_requests', {
      'p_company_id': company,
      'p_status': status,
    }),
  );
  Future<Json> self(String company) async =>
      object(await invoke('get_my_attendance', {'p_company_id': company}));
  Future<Json> saveManualPolicy(
    String company,
    bool enabled,
    int version,
    String key,
  ) async => object(
    await invoke('save_manual_attendance_policy', {
      'p_company_id': company,
      'p_enabled': enabled,
      'p_expected_version': version,
      'p_idempotency_key': key,
    }),
  );
  Future<Json> manualPunch(
    String company,
    String kind,
    String reason,
    String key,
  ) async => object(
    await invoke('manual_punch_attendance', {
      'p_company_id': company,
      'p_kind': kind,
      'p_reason': reason,
      'p_idempotency_key': key,
    }),
  );
  Future<Json> cancelManual(String company, String reason, String key) async =>
      object(
        await invoke('cancel_manual_check_in', {
          'p_company_id': company,
          'p_reason': reason,
          'p_idempotency_key': key,
        }),
      );
  Future<Json> mark(Json values) async =>
      object(await invoke('mark_attendance', values));
  Future<Json> correct(Json values) async =>
      object(await invoke('request_attendance_correction', values));
  Future<Json> decide(
    String id,
    bool approve,
    String reason,
    String key,
  ) async => object(
    await invoke('decide_attendance_request', {
      'p_request_id': id,
      'p_approve': approve,
      'p_reason': reason,
      'p_idempotency_key': key,
    }),
  );
  Future<Json> cancel(String id, String key) async => object(
    await invoke('cancel_attendance_request', {
      'p_request_id': id,
      'p_idempotency_key': key,
    }),
  );
  Future<Json> punch(Json values) async =>
      object(await invoke('punch_attendance', values));
  Future<Json> savePolicy(Json values) async =>
      object(await invoke('save_attendance_policy', values));
  Future<Json> saveWorkplace(Json values) async =>
      object(await invoke('save_attendance_workplace', values));
}
