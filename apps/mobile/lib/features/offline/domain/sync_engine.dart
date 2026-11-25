import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/errors/app_error.dart';
import '../../attendance/domain/attendance_models.dart' as attendance;
import '../../attendance/domain/attendance_repository.dart';
import 'connectivity_service.dart';
import 'offline_models.dart';
import 'offline_repository.dart';

typedef SyncCallback = Future<Map<String, dynamic>> Function(
    String function, Map<String, dynamic> params);

class SyncEngine extends ChangeNotifier {
  final OfflineRepository offlineRepository;
  final ConnectivityService connectivityService;
  final AttendanceRepository attendanceRepository;

  SyncStatus _status = SyncStatus.pending;
  int _pendingCount = 0;
  bool _isOnline = true;
  Timer? _retryTimer;
  Timer? _monitoringTimer;
  String? _companyId;
  String? _employeeId;

  // Retry backoff: 5s, 15s, 45s, then 5min intervals
  static const List<Duration> retryBackoff = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 45),
    Duration(minutes: 5),
  ];
  static const int maxRetries = 10;

  SyncEngine({
    required this.offlineRepository,
    required this.connectivityService,
    required this.attendanceRepository,
  });

  SyncStatus get status => _status;
  int get pendingCount => _pendingCount;
  bool get isOnline => _isOnline;

  Future<void> initialize({
    required String companyId,
    required String employeeId,
  }) async {
    _companyId = companyId;
    _employeeId = employeeId;

    await offlineRepository.initialize();
    await connectivityService.startMonitoring();

    _isOnline = await connectivityService
        .isConnected();

    // Monitor connectivity changes
    connectivityService.connectionStatusStream.listen(
      (isConnected) {
        _isOnline = isConnected;
        if (isConnected) {
          _startSync();
        }
        notifyListeners();
      },
    );

    _updatePendingCount();

    // Initial sync if online
    if (_isOnline) {
      _startSync();
    }
  }

  Future<void> queueCheckIn({
    required String id,
    required String employeeId,
    required DateTime timestamp,
    String? location,
  }) async {
    final checkIn = PendingCheckIn(
      id: id,
      employeeId: employeeId,
      timestamp: timestamp,
      location: location,
    );

    await offlineRepository
        .addPendingCheckIn(checkIn);

    final queueItem = SyncQueueItem(
      id: '${id}_checkin',
      operationType: 'CHECK_IN',
      operationId: id,
    );
    await offlineRepository
        .addToSyncQueue(queueItem);

    await _updatePendingCount();
    notifyListeners();

    if (_isOnline) {
      _startSync();
    }
  }

  Future<void> queueCheckOut({
    required String id,
    required String checkInId,
    required DateTime timestamp,
    String? location,
  }) async {
    final checkOut = PendingCheckOut(
      id: id,
      checkInId: checkInId,
      timestamp: timestamp,
      location: location,
    );

    await offlineRepository
        .addPendingCheckOut(checkOut);

    final queueItem = SyncQueueItem(
      id: '${id}_checkout',
      operationType: 'CHECK_OUT',
      operationId: id,
    );
    await offlineRepository
        .addToSyncQueue(queueItem);

    await _updatePendingCount();
    notifyListeners();

    if (_isOnline) {
      _startSync();
    }
  }

  void _startSync() {
    if (_status == SyncStatus.syncing) return;

    _retryTimer?.cancel();
    _syncAll();
  }

  Future<void> _syncAll() async {
    _status = SyncStatus.syncing;
    notifyListeners();

    try {
      final queue = await offlineRepository
          .getSyncQueue();

      if (queue.isEmpty) {
        _status = SyncStatus.synced;
        notifyListeners();
        return;
      }

      for (final item in queue) {
        await _syncQueueItem(item);
      }

      _status = SyncStatus.synced;
      await _updatePendingCount();
    } catch (e) {
      _status = SyncStatus.failed;
      _scheduleRetry();
    }
    notifyListeners();
  }

  Future<void> _syncQueueItem(
      SyncQueueItem queueItem) async {
    if (queueItem.operationType == 'CHECK_IN') {
      await _syncCheckIn(queueItem);
    } else if (queueItem.operationType ==
        'CHECK_OUT') {
      await _syncCheckOut(queueItem);
    }
  }

  Future<void> _syncCheckIn(
      SyncQueueItem queueItem) async {
    final checkIn = await offlineRepository
        .getPendingCheckInById(
            queueItem.operationId);

    if (checkIn == null) {
      await offlineRepository
          .removeFromSyncQueue(queueItem.id);
      return;
    }

    try {
      // Check for duplicates
      final existingCheckIn =
          await _checkForDuplicate(
        checkIn.employeeId,
        checkIn.timestamp,
      );

      if (existingCheckIn != null) {
        checkIn.serverRecordId =
            existingCheckIn['id'];
        checkIn.status = 'SYNCED';
        await offlineRepository
            .updatePendingCheckIn(checkIn);
        await offlineRepository
            .removeFromSyncQueue(queueItem.id);
        return;
      }

      // Sync to server
      final result =
          await attendanceRepository.punch({
        'p_company_id': _companyId,
        'p_kind': 'check_in',
        'p_location': checkIn.location,
        'p_timestamp': checkIn.timestamp
            .toUtc()
            .toIso8601String(),
      });

      checkIn.serverRecordId =
          result['record']?['id'];
      checkIn.status = 'SYNCED';
      checkIn.retryCount = 0;
      checkIn.errorMessage = null;

      await offlineRepository
          .updatePendingCheckIn(checkIn);
      await offlineRepository
          .removeFromSyncQueue(queueItem.id);
    } catch (e) {
      checkIn.retryCount++;
      checkIn.lastRetryTime = DateTime.now();
      checkIn.errorMessage = e.toString();

      if (checkIn.retryCount >= maxRetries) {
        checkIn.status = 'FAILED';
        await offlineRepository
            .updatePendingCheckIn(checkIn);
      } else {
        await offlineRepository
            .updatePendingCheckIn(checkIn);
        _scheduleRetry();
      }
    }
  }

  Future<void> _syncCheckOut(
      SyncQueueItem queueItem) async {
    final checkOut = await offlineRepository
        .getPendingCheckOutById(
            queueItem.operationId);

    if (checkOut == null) {
      await offlineRepository
          .removeFromSyncQueue(queueItem.id);
      return;
    }

    try {
      final result =
          await attendanceRepository.punch({
        'p_company_id': _companyId,
        'p_kind': 'check_out',
        'p_check_in_id': checkOut.checkInId,
        'p_location': checkOut.location,
        'p_timestamp': checkOut.timestamp
            .toUtc()
            .toIso8601String(),
      });

      checkOut.status = 'SYNCED';
      checkOut.retryCount = 0;
      checkOut.errorMessage = null;

      await offlineRepository
          .updatePendingCheckOut(checkOut);
      await offlineRepository
          .removeFromSyncQueue(queueItem.id);
    } catch (e) {
      checkOut.retryCount++;
      checkOut.lastRetryTime = DateTime.now();
      checkOut.errorMessage = e.toString();

      if (checkOut.retryCount >= maxRetries) {
        checkOut.status = 'FAILED';
        await offlineRepository
            .updatePendingCheckOut(checkOut);
      } else {
        await offlineRepository
            .updatePendingCheckOut(checkOut);
        _scheduleRetry();
      }
    }
  }

  Future<Map<String, dynamic>?> _checkForDuplicate(
    String employeeId,
    DateTime timestamp,
  ) async {
    try {
      // Check in local offline storage first
      final exists =
          await offlineRepository.checkInExists(
        employeeId,
        timestamp,
        window: const Duration(minutes: 5),
      );

      if (exists) {
        return {};
      }

      // Check in backend
      final result =
          await attendanceRepository.detail(
        _companyId!,
        employeeId,
        timestamp.toIso8601String().substring(0, 10),
      );

      if (result['record'] != null) {
        return result['record'];
      }
    } catch (e) {
      // Silently fail - will retry on next sync
    }
    return null;
  }

  void _scheduleRetry() {
    if (!_isOnline) return;

    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 5), () {
      if (_isOnline) {
        _startSync();
      }
    });
  }

  Future<void> _updatePendingCount() async {
    _pendingCount =
        await offlineRepository.getPendingCount();
  }

  Future<void> manualRetry() async {
    if (_isOnline) {
      _startSync();
    }
  }

  Future<List<PendingCheckIn>>
      getPendingCheckIns() async {
    return offlineRepository.getPendingCheckIns();
  }

  Future<List<PendingCheckOut>>
      getPendingCheckOuts() async {
    return offlineRepository.getPendingCheckOuts();
  }

  Future<void> clearFailed() async {
    final checkIns = await offlineRepository
        .getPendingCheckIns();
    final checkOuts = await offlineRepository
        .getPendingCheckOuts();

    for (final checkIn
        in checkIns.where((c) =>
            c.status == 'FAILED')) {
      await offlineRepository
          .deletePendingCheckIn(checkIn.id);
    }

    for (final checkOut
        in checkOuts.where((c) =>
            c.status == 'FAILED')) {
      await offlineRepository
          .deletePendingCheckOut(checkOut.id);
    }

    await _updatePendingCount();
    notifyListeners();
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _monitoringTimer?.cancel();
    connectivityService.stopMonitoring();
    super.dispose();
  }
}
