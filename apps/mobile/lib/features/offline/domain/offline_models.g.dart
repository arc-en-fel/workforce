// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'offline_models.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class PendingCheckInAdapter extends TypeAdapter<PendingCheckIn> {
  @override
  final int typeId = 20;

  @override
  PendingCheckIn read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return PendingCheckIn(
      id: fields[0] as String,
      employeeId: fields[1] as String,
      timestamp: fields[2] as DateTime,
      location: fields[3] as String?,
      status: fields[4] as String,
      retryCount: fields[5] as int,
    )
      ..lastRetryTime = fields[6] as DateTime?
      ..errorMessage = fields[7] as String?
      ..serverRecordId = fields[8] as String?
      ..createdAt = fields[9] as int?;
  }

  @override
  void write(BinaryWriter writer, PendingCheckIn obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.employeeId)
      ..writeByte(2)
      ..write(obj.timestamp)
      ..writeByte(3)
      ..write(obj.location)
      ..writeByte(4)
      ..write(obj.status)
      ..writeByte(5)
      ..write(obj.retryCount)
      ..writeByte(6)
      ..write(obj.lastRetryTime)
      ..writeByte(7)
      ..write(obj.errorMessage)
      ..writeByte(8)
      ..write(obj.serverRecordId)
      ..writeByte(9)
      ..write(obj.createdAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PendingCheckInAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class PendingCheckOutAdapter extends TypeAdapter<PendingCheckOut> {
  @override
  final int typeId = 21;

  @override
  PendingCheckOut read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return PendingCheckOut(
      id: fields[0] as String,
      checkInId: fields[1] as String,
      timestamp: fields[2] as DateTime,
      location: fields[3] as String?,
      status: fields[4] as String,
      retryCount: fields[5] as int,
    )
      ..lastRetryTime = fields[6] as DateTime?
      ..errorMessage = fields[7] as String?
      ..createdAt = fields[8] as int?;
  }

  @override
  void write(BinaryWriter writer, PendingCheckOut obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.checkInId)
      ..writeByte(2)
      ..write(obj.timestamp)
      ..writeByte(3)
      ..write(obj.location)
      ..writeByte(4)
      ..write(obj.status)
      ..writeByte(5)
      ..write(obj.retryCount)
      ..writeByte(6)
      ..write(obj.lastRetryTime)
      ..writeByte(7)
      ..write(obj.errorMessage)
      ..writeByte(8)
      ..write(obj.createdAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PendingCheckOutAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class SyncQueueItemAdapter extends TypeAdapter<SyncQueueItem> {
  @override
  final int typeId = 22;

  @override
  SyncQueueItem read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return SyncQueueItem(
      id: fields[0] as String,
      operationType: fields[1] as String,
      operationId: fields[2] as String,
      status: fields[4] as String,
    )
      ..createdAt = fields[3] as DateTime
      ..retryCount = fields[5] as int
      ..lastRetryTime = fields[6] as DateTime?
      ..errorMessage = fields[7] as String?;
  }

  @override
  void write(BinaryWriter writer, SyncQueueItem obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.operationType)
      ..writeByte(2)
      ..write(obj.operationId)
      ..writeByte(3)
      ..write(obj.createdAt)
      ..writeByte(4)
      ..write(obj.status)
      ..writeByte(5)
      ..write(obj.retryCount)
      ..writeByte(6)
      ..write(obj.lastRetryTime)
      ..writeByte(7)
      ..write(obj.errorMessage);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncQueueItemAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
