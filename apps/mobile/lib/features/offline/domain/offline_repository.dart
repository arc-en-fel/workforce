import 'offline_models.dart';

abstract class OfflineRepository {
  /// Initialize local storage
  Future<void> initialize();

  /// Add a pending check-in
  Future<void> addPendingCheckIn(PendingCheckIn checkIn);

  /// Add a pending check-out
  Future<void> addPendingCheckOut(PendingCheckOut checkOut);

  /// Get all pending check-ins
  Future<List<PendingCheckIn>> getPendingCheckIns();

  /// Get all pending check-outs
  Future<List<PendingCheckOut>> getPendingCheckOuts();

  /// Get pending check-in by ID
  Future<PendingCheckIn?> getPendingCheckInById(String id);

  /// Get pending check-out by ID
  Future<PendingCheckOut?> getPendingCheckOutById(String id);

  /// Update pending check-in
  Future<void> updatePendingCheckIn(PendingCheckIn checkIn);

  /// Update pending check-out
  Future<void> updatePendingCheckOut(PendingCheckOut checkOut);

  /// Delete pending check-in
  Future<void> deletePendingCheckIn(String id);

  /// Delete pending check-out
  Future<void> deletePendingCheckOut(String id);

  /// Get sync queue
  Future<List<SyncQueueItem>> getSyncQueue();

  /// Add item to sync queue
  Future<void> addToSyncQueue(SyncQueueItem item);

  /// Update sync queue item
  Future<void> updateSyncQueueItem(SyncQueueItem item);

  /// Remove from sync queue
  Future<void> removeFromSyncQueue(String id);

  /// Clear all sync queue
  Future<void> clearSyncQueue();

  /// Get pending count
  Future<int> getPendingCount();

  /// Get failed count
  Future<int> getFailedCount();

  /// Check if offline record exists for employee/timestamp
  Future<bool> checkInExists(
    String employeeId,
    DateTime timestamp, {
    Duration window = const Duration(minutes: 5),
  });

  /// Get check-in record hash for conflict detection
  Future<String?> getCheckInHash(String id);

  /// Store check-in hash
  Future<void> storeCheckInHash(String id, String hash);

  /// Close storage
  Future<void> close();
}
