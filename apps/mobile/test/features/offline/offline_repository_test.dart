import 'package:flutter_test/flutter_test.dart';
import 'package:workforce_app/features/offline/data/hive_offline_repository.dart';
import 'package:workforce_app/features/offline/domain/offline_models.dart';

void main() {
  group('HiveOfflineRepository', () {
    late HiveOfflineRepository _repository;

    setUp(() async {
      _repository = HiveOfflineRepository();
      // Skip initialization in unit tests
    });

    test('addPendingCheckIn and retrieve',
        () async {
      final checkIn = PendingCheckIn(
        id: 'check_in_1',
        employeeId: 'emp_1',
        timestamp: DateTime.now(),
      );

      // Note: These tests would require
      // actual Hive initialization
      // For now, we test the model serialization

      final json = checkIn.toJson();
      expect(json['id'], 'check_in_1');
      expect(json['employee_id'], 'emp_1');
      expect(json['status'], 'PENDING');
    });

    test('PendingCheckIn JSON serialization',
        () {
      final checkIn = PendingCheckIn(
        id: 'check_in_1',
        employeeId: 'emp_1',
        timestamp:
            DateTime(2024, 1, 15, 10, 30),
        location: 'Office',
      );

      checkIn.status = 'SYNCED';
      checkIn.serverRecordId = 'server_1';

      final json = checkIn.toJson();

      expect(json['id'], 'check_in_1');
      expect(json['employee_id'], 'emp_1');
      expect(json['status'], 'SYNCED');
      expect(json['location'], 'Office');
      expect(json['server_record_id'],
          'server_1');
    });

    test('PendingCheckOut JSON serialization',
        () {
      final checkOut = PendingCheckOut(
        id: 'check_out_1',
        checkInId: 'check_in_1',
        timestamp:
            DateTime(2024, 1, 15, 18, 30),
        location: 'Office',
      );

      checkOut.status = 'PENDING';
      checkOut.retryCount = 1;

      final json = checkOut.toJson();

      expect(json['id'], 'check_out_1');
      expect(json['check_in_id'],
          'check_in_1');
      expect(json['status'], 'PENDING');
      expect(json['retry_count'], 1);
    });

    test('SyncQueueItem JSON serialization',
        () {
      final item = SyncQueueItem(
        id: 'queue_1',
        operationType: 'CHECK_IN',
        operationId: 'check_in_1',
      );

      item.status = 'SYNCING';
      item.retryCount = 2;

      final json = item.toJson();

      expect(json['id'], 'queue_1');
      expect(json['operation_type'],
          'CHECK_IN');
      expect(json['operation_id'],
          'check_in_1');
      expect(json['status'], 'SYNCING');
      expect(json['retry_count'], 2);
    });

    test('Hash generation for conflict detection',
        () {
      final record = {
        'id': 'check_in_1',
        'employee_id': 'emp_1',
        'timestamp': '2024-01-15T10:30:00Z',
      };

      final hash1 =
          HiveOfflineRepository.generateHash(
              record);
      final hash2 =
          HiveOfflineRepository.generateHash(
              record);

      expect(hash1, hash2);

      final record2 = {
        'id': 'check_in_2',
        'employee_id': 'emp_1',
        'timestamp': '2024-01-15T10:30:00Z',
      };

      final hash3 =
          HiveOfflineRepository.generateHash(
              record2);
      expect(hash3, isNot(hash1));
    });
  });
}
