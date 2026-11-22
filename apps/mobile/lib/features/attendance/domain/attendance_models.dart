typedef Json = Map<String, dynamic>;
Json object(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
List<Json> objects(Object? value) =>
    (value as List? ?? []).map(object).toList();
String dateOnly(DateTime date) => date.toIso8601String().substring(0, 10);
// Calendar arithmetic must not inherit the device's daylight-saving offset.
String calendarDaysBefore(String day, int days) =>
    dateOnly(DateTime.parse('${day}T00:00:00Z').subtract(Duration(days: days)));
String attendanceLabel(String status) => switch (status) {
  'present' => 'Present',
  'half_day' => 'Half day',
  'absent' => 'Absent',
  _ => 'Unmarked',
};
String minutesLabel(num? minutes) => minutes == null
    ? 'Not recorded'
    : '${minutes ~/ 60}h ${minutes.toInt() % 60}m';

class AttendanceRecord {
  AttendanceRecord(Json value) : data = Map.unmodifiable(value);
  final Json data;
  String? get id => data['id'] as String?;
  String get status => data['status'] as String? ?? 'unmarked';
  int get version => (data['row_version'] as num?)?.toInt() ?? 0;
  bool get locked => data['locked_at'] != null;
  String? get punchIn => data['punch_in_local'] as String?;
  String? get punchOut => data['punch_out_local'] as String?;
  int? get workedMinutes => (data['worked_minutes'] as num?)?.toInt();
}

class AttendanceDay {
  AttendanceDay(Json value)
    : date = value['date'] as String,
      timezone = value['timezone'] as String,
      total = (value['total'] as num).toInt(),
      pendingTotal = (value['pending_total'] as num?)?.toInt() ?? 0,
      summary = object(value['summary']),
      items = objects(value['items']);
  final String date, timezone;
  final int total, pendingTotal;
  final Json summary;
  final List<Json> items;
}

String attendanceRequestLabel(String? kind) => switch (kind) {
  'correction' => 'Correction',
  'manual_session' => 'Manual check-in/out',
  'location_exception' => 'Location exception',
  _ => 'Attendance request',
};
