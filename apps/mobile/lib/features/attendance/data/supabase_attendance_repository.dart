import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';

class SupabaseAttendanceRepository extends AttendanceRepository {
  SupabaseAttendanceRepository(this.client);
  final SupabaseClient client;
  @override
  Future<dynamic> invoke(String function, Json parameters) =>
      client.rpc(function, params: parameters);
}
