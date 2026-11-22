import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../../../core/errors/app_error.dart';
import '../domain/attendance_models.dart';
import '../domain/attendance_repository.dart';
import '../domain/location_service.dart';

class PunchController extends ChangeNotifier {
  PunchController({
    required this.repository,
    required this.location,
    required this.company,
  });
  final AttendanceRepository repository;
  final LocationService location;
  final String company;
  bool busy = false, _closed = false;
  String? error, message;
  Json? _pending;
  bool get retryPending => _pending != null;
  Future<bool> submit(String kind) async {
    if (busy || _closed) return false;
    busy = true;
    error = null;
    message = null;
    notifyListeners();
    try {
      if (_pending == null) {
        final fix = await location.current();
        if (_closed) return false;
        _pending = {
          'p_company_id': company,
          'p_kind': kind,
          'p_latitude': fix.latitude,
          'p_longitude': fix.longitude,
          'p_accuracy_m': fix.accuracy,
          'p_idempotency_key': const Uuid().v4(),
        };
      }
      final result = await repository.punch(Map.of(_pending!));
      _pending = null;
      message = result['pending_review'] == true
          ? 'Location exception submitted for review. The punch is pending approval.'
          : 'Attendance punch recorded.';
      return true;
    } on LocationFailure catch (e) {
      error = e.message;
    } on PostgrestException catch (e) {
      _pending = null;
      error = errorMessage(e);
    } on Object catch (e) {
      error = errorMessage(e);
    } finally {
      busy = false;
      if (!_closed) notifyListeners();
    }
    return false;
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
