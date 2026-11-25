import 'package:hive_flutter/hive_flutter.dart';

part 'offline_models.g.dart';

typedef Json = Map<String, dynamic>;

enum SyncStatus {
  pending,
  syncing,
  synced,
  failed,
}

enum OperationType {
  checkIn,
  checkOut,
}

@HiveType(typeId: 20)
class PendingCheckIn extends HiveObject {
  @HiveField(0)
  late String id;

  @HiveField(1)
  late String employeeId;

  @HiveField(2)
  late DateTime timestamp;

  @HiveField(3)
  String? location;

  @HiveField(4)
  late String status; // PENDING, SYNCED, FAILED

  @HiveField(5)
  int retryCount = 0;

  @HiveField(6)
  DateTime? lastRetryTime;

  @HiveField(7)
  String? errorMessage;

  @HiveField(8)
  String? serverRecordId;

  @HiveField(9)
  int? createdAt; // milliseconds since epoch

  PendingCheckIn({
    required this.id,
    required this.employeeId,
    required this.timestamp,
    this.location,
    this.status = 'PENDING',
    this.retryCount = 0,
  }) {
    createdAt = DateTime.now().millisecondsSinceEpoch;
  }

  PendingCheckIn.empty();

  Json toJson() => {
        'id': id,
        'employee_id': employeeId,
        'timestamp': timestamp.toIso8601String(),
        'location': location,
        'status': status,
        'retry_count': retryCount,
        'last_retry_time':
            lastRetryTime?.toIso8601String(),
        'error_message': errorMessage,
        'server_record_id': serverRecordId,
      };
}

@HiveType(typeId: 21)
class PendingCheckOut extends HiveObject {
  @HiveField(0)
  late String id;

  @HiveField(1)
  late String checkInId;

  @HiveField(2)
  late DateTime timestamp;

  @HiveField(3)
  String? location;

  @HiveField(4)
  late String status; // PENDING, SYNCED, FAILED

  @HiveField(5)
  int retryCount = 0;

  @HiveField(6)
  DateTime? lastRetryTime;

  @HiveField(7)
  String? errorMessage;

  @HiveField(8)
  int? createdAt; // milliseconds since epoch

  PendingCheckOut({
    required this.id,
    required this.checkInId,
    required this.timestamp,
    this.location,
    this.status = 'PENDING',
    this.retryCount = 0,
  }) {
    createdAt = DateTime.now().millisecondsSinceEpoch;
  }

  PendingCheckOut.empty();

  Json toJson() => {
        'id': id,
        'check_in_id': checkInId,
        'timestamp': timestamp.toIso8601String(),
        'location': location,
        'status': status,
        'retry_count': retryCount,
        'last_retry_time':
            lastRetryTime?.toIso8601String(),
        'error_message': errorMessage,
      };
}

@HiveType(typeId: 22)
class SyncQueueItem extends HiveObject {
  @HiveField(0)
  late String id;

  @HiveField(1)
  late String operationType; // 'CHECK_IN' or 'CHECK_OUT'

  @HiveField(2)
  late String operationId; // references PendingCheckIn or PendingCheckOut

  @HiveField(3)
  late DateTime createdAt;

  @HiveField(4)
  late String status; // PENDING, SYNCING, SYNCED, FAILED

  @HiveField(5)
  int retryCount = 0;

  @HiveField(6)
  DateTime? lastRetryTime;

  @HiveField(7)
  String? errorMessage;

  SyncQueueItem({
    required this.id,
    required this.operationType,
    required this.operationId,
    this.status = 'PENDING',
  }) {
    createdAt = DateTime.now();
  }

  SyncQueueItem.empty();

  Json toJson() => {
        'id': id,
        'operation_type': operationType,
        'operation_id': operationId,
        'created_at': createdAt.toIso8601String(),
        'status': status,
        'retry_count': retryCount,
        'last_retry_time':
            lastRetryTime?.toIso8601String(),
        'error_message': errorMessage,
      };
}
