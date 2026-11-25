import 'package:json_annotation/json_annotation.dart';

// Note: JSON serialization is handled manually in this implementation
// to avoid adding new dependencies to the project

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

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      recipientId: json['recipient_id'] as String,
      notificationType: json['notification_type'] as String,
      title: json['title'] as String,
      message: json['message'] as String,
      isRead: json['is_read'] as bool? ?? false,
      readAt: json['read_at'] != null
          ? DateTime.parse(json['read_at'] as String)
          : null,
      relatedEntityType: json['related_entity_type'] as String?,
      relatedEntityId: json['related_entity_id'] as String?,
      actionUrl: json['action_url'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'company_id': companyId,
    'recipient_id': recipientId,
    'notification_type': notificationType,
    'title': title,
    'message': message,
    'is_read': isRead,
    'read_at': readAt?.toIso8601String(),
    'related_entity_type': relatedEntityType,
    'related_entity_id': relatedEntityId,
    'action_url': actionUrl,
    'created_at': createdAt.toIso8601String(),
  };

  bool get isUnread => !isRead;
}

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

  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      id: json['id'] as String,
      companyId: json['company_id'] as String,
      title: json['title'] as String,
      content: json['content'] as String,
      priority: json['priority'] as String? ?? 'NORMAL',
      targetRoles: List<String>.from(json['target_roles'] as List? ?? []),
      targetDepartment: json['target_department'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      publishedAt: DateTime.parse(json['published_at'] as String),
      expiresAt: json['expires_at'] != null
          ? DateTime.parse(json['expires_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'company_id': companyId,
    'title': title,
    'content': content,
    'priority': priority,
    'target_roles': targetRoles,
    'target_department': targetDepartment,
    'is_active': isActive,
    'published_at': publishedAt.toIso8601String(),
    'expires_at': expiresAt?.toIso8601String(),
  };

  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);

  bool get isPriority => priority == 'HIGH' || priority == 'URGENT';
}
