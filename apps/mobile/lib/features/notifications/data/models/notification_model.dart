import 'package:json_annotation/json_annotation.dart';

part 'notification_model.g.dart';

@JsonSerializable()
class AppNotification {
  final String id;
  final String companyId;
  final String recipientId;
  final String notificationType;
  final String title;
  final String message;
  final bool isRead;
  final DateTime? readAt;
  final String? relatedEntityType;
  final String? relatedEntityId;
  final String? actionUrl;
  final DateTime createdAt;

  AppNotification({
    required this.id,
    required this.companyId,
    required this.recipientId,
    required this.notificationType,
    required this.title,
    required this.message,
    required this.isRead,
    this.readAt,
    this.relatedEntityType,
    this.relatedEntityId,
    this.actionUrl,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      _$AppNotificationFromJson(json);

  Map<String, dynamic> toJson() => _$AppNotificationToJson(this);

  bool get isUnread => !isRead;
}

@JsonSerializable()
class Announcement {
  final String id;
  final String companyId;
  final String title;
  final String content;
  final String priority;
  final List<String> targetRoles;
  final String? targetDepartment;
  final bool isActive;
  final DateTime publishedAt;
  final DateTime? expiresAt;

  Announcement({
    required this.id,
    required this.companyId,
    required this.title,
    required this.content,
    required this.priority,
    required this.targetRoles,
    this.targetDepartment,
    required this.isActive,
    required this.publishedAt,
    this.expiresAt,
  });

  factory Announcement.fromJson(Map<String, dynamic> json) =>
      _$AnnouncementFromJson(json);

  Map<String, dynamic> toJson() => _$AnnouncementToJson(this);

  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);

  bool get isPriority => priority == 'HIGH' || priority == 'URGENT';
}
