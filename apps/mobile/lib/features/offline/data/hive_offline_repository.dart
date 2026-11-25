import 'package:crypto/crypto.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../domain/offline_models.dart';
import '../domain/offline_repository.dart';

class HiveOfflineRepository implements OfflineRepository {
  late Box<PendingCheckIn> _checkInBox;
  late Box<PendingCheckOut> _checkOutBox;
  late Box<SyncQueueItem> _syncQueueBox;
  late Box<String> _hashBox;

  @override
  Future<void> initialize() async {
    await Hive.initFlutter();
    Hive.registerAdapter(PendingCheckInAdapter());
    Hive.registerAdapter(PendingCheckOutAdapter());
    Hive.registerAdapter(SyncQueueItemAdapter());

    _checkInBox =
        await Hive.openBox<PendingCheckIn>(
            'pending_check_ins');
    _checkOutBox =
        await Hive.openBox<PendingCheckOut>(
            'pending_check_outs');
    _syncQueueBox =
        await Hive.openBox<SyncQueueItem>(
            'sync_queue');
    _hashBox =
        await Hive.openBox<String>('check_in_hashes');
  }

  @override
  Future<void> addPendingCheckIn(
      PendingCheckIn checkIn) async {
    await _checkInBox.put(checkIn.id, checkIn);
  }

  @override
  Future<void> addPendingCheckOut(
      PendingCheckOut checkOut) async {
    await _checkOutBox.put(checkOut.id, checkOut);
  }

  @override
  Future<List<PendingCheckIn>> getPendingCheckIns() async {
    return _checkInBox.values.toList();
  }

  @override
  Future<List<PendingCheckOut>> getPendingCheckOuts() async {
    return _checkOutBox.values.toList();
  }

  @override
  Future<PendingCheckIn?> getPendingCheckInById(
      String id) async {
    return _checkInBox.get(id);
  }

  @override
  Future<PendingCheckOut?> getPendingCheckOutById(
      String id) async {
    return _checkOutBox.get(id);
  }

  @override
  Future<void> updatePendingCheckIn(
      PendingCheckIn checkIn) async {
    await _checkInBox.put(checkIn.id, checkIn);
  }

  @override
  Future<void> updatePendingCheckOut(
      PendingCheckOut checkOut) async {
    await _checkOutBox.put(checkOut.id, checkOut);
  }

  @override
  Future<void> deletePendingCheckIn(String id) async {
    await _checkInBox.delete(id);
  }

  @override
  Future<void> deletePendingCheckOut(String id) async {
    await _checkOutBox.delete(id);
  }

  @override
  Future<List<SyncQueueItem>> getSyncQueue() async {
    return _syncQueueBox.values.toList();
  }

  @override
  Future<void> addToSyncQueue(SyncQueueItem item) async {
    await _syncQueueBox.put(item.id, item);
  }

  @override
  Future<void> updateSyncQueueItem(
      SyncQueueItem item) async {
    await _syncQueueBox.put(item.id, item);
  }

  @override
  Future<void> removeFromSyncQueue(String id) async {
    await _syncQueueBox.delete(id);
  }

  @override
  Future<void> clearSyncQueue() async {
    await _syncQueueBox.clear();
  }

  @override
  Future<int> getPendingCount() async {
    final checkIns = _checkInBox.values
        .where((item) => item.status == 'PENDING')
        .length;
    final checkOuts = _checkOutBox.values
        .where((item) => item.status == 'PENDING')
        .length;
    return checkIns + checkOuts;
  }

  @override
  Future<int> getFailedCount() async {
    final checkIns = _checkInBox.values
        .where((item) => item.status == 'FAILED')
        .length;
    final checkOuts = _checkOutBox.values
        .where((item) => item.status == 'FAILED')
        .length;
    return checkIns + checkOuts;
  }

  @override
  Future<bool> checkInExists(
    String employeeId,
    DateTime timestamp, {
    Duration window = const Duration(minutes: 5),
  }) async {
    final windowStart = timestamp.subtract(window);
    final windowEnd = timestamp.add(window);

    for (final checkIn in _checkInBox.values) {
      if (checkIn.employeeId == employeeId &&
          checkIn.timestamp.isAfter(windowStart) &&
          checkIn.timestamp.isBefore(windowEnd)) {
        return true;
      }
    }
    return false;
  }

  @override
  Future<String?> getCheckInHash(String id) async {
    return _hashBox.get(id);
  }

  @override
  Future<void> storeCheckInHash(
      String id, String hash) async {
    await _hashBox.put(id, hash);
  }

  @override
  Future<void> close() async {
    await _checkInBox.close();
    await _checkOutBox.close();
    await _syncQueueBox.close();
    await _hashBox.close();
  }

  /// Generate hash for check-in record
  static String generateHash(Map<String, dynamic> record) {
    final json = record.toString();
    return sha256.convert(json.codeUnits).toString();
  }
}
