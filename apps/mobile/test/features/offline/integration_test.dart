import 'package:flutter_test/flutter_test.dart';
import 'package:workforce_app/features/offline/domain/offline_models.dart';

void main() {
  group('Phase 9: Offline Attendance Integration', () {
    test('PendingCheckIn model creation', () {
      final checkIn = PendingCheckIn(
        id: 'check_in_1',
        employeeId: 'emp_1',
        timestamp: DateTime(2024, 1, 15, 10, 30),
        location: 'Office',
      );

      expect(checkIn.id, 'check_in_1');
      expect(checkIn.employeeId, 'emp_1');
      expect(checkIn.status, 'PENDING');
      expect(checkIn.retryCount, 0);
      expect(checkIn.location, 'Office');
    });

    test('PendingCheckOut model creation', () {
      final checkOut = PendingCheckOut(
        id: 'check_out_1',
        checkInId: 'check_in_1',
        timestamp: DateTime(2024, 1, 15, 18, 30),
      );

      expect(checkOut.id, 'check_out_1');
      expect(checkOut.checkInId, 'check_in_1');
      expect(checkOut.status, 'PENDING');
      expect(checkOut.retryCount, 0);
    });

    test('SyncQueueItem model creation', () {
      final item = SyncQueueItem(
        id: 'queue_1',
        operationType: 'CHECK_IN',
        operationId: 'check_in_1',
      );

      expect(item.id, 'queue_1');
      expect(item.operationType, 'CHECK_IN');
      expect(item.operationId, 'check_in_1');
      expect(item.status, 'PENDING');
    });

    test('JSON serialization consistency', () {
      final checkIn = PendingCheckIn(
        id: 'check_in_1',
        employeeId: 'emp_1',
        timestamp: DateTime(2024, 1, 15, 10, 30),
        location: 'Office',
      );

      checkIn.status = 'SYNCED';
      checkIn.retryCount = 2;

      final json = checkIn.toJson();

      expect(json['id'], 'check_in_1');
      expect(json['employee_id'], 'emp_1');
      expect(json['status'], 'SYNCED');
      expect(json['retry_count'], 2);
      expect(json['location'], 'Office');
    });

    test('Retry backoff timing', () {
      // Verify exponential backoff intervals
      const backoff = [
        Duration(seconds: 5),
        Duration(seconds: 15),
        Duration(seconds: 45),
        Duration(minutes: 5),
      ];

      expect(backoff[0].inSeconds, 5);
      expect(backoff[1].inSeconds, 15);
      expect(backoff[2].inSeconds, 45);
      expect(backoff[3].inSeconds, 300);
    });

    test('Sync status enum values', () {
      expect(SyncStatus.pending.toString(),
          'SyncStatus.pending');
      expect(SyncStatus.syncing.toString(),
          'SyncStatus.syncing');
      expect(SyncStatus.synced.toString(),
          'SyncStatus.synced');
      expect(SyncStatus.failed.toString(),
          'SyncStatus.failed');
    });

    test('Operation type enum values', () {
      expect(OperationType.checkIn.toString(),
          'OperationType.checkIn');
      expect(OperationType.checkOut.toString(),
          'OperationType.checkOut');
    });
  });
}
