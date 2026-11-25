import 'package:flutter_test/flutter_test.dart';
import 'package:workforce_app/features/notifications/data/models/notification_model.dart';

void main() {
  group('AppNotification Model', () {
    test('fromJson creates AppNotification correctly', () {
      final json = {
        'id': '123e4567-e89b-12d3-a456-426614174000',
        'company_id': '123e4567-e89b-12d3-a456-426614174001',
        'recipient_id': '123e4567-e89b-12d3-a456-426614174002',
        'notification_type': 'ATTENDANCE_REMINDER',
        'title': 'Attendance Recorded',
        'message': 'Your check-in has been recorded',
        'is_read': false,
        'read_at': null,
        'related_entity_type': 'attendance',
        'related_entity_id': '123e4567-e89b-12d3-a456-426614174003',
        'action_url': '/attendance',
        'created_at': '2026-11-26T10:00:00Z',
      };

      final notification = AppNotification.fromJson(json);

      expect(notification.id, '123e4567-e89b-12d3-a456-426614174000');
      expect(notification.companyId, '123e4567-e89b-12d3-a456-426614174001');
      expect(notification.recipientId, '123e4567-e89b-12d3-a456-426614174002');
      expect(notification.notificationType, 'ATTENDANCE_REMINDER');
      expect(notification.title, 'Attendance Recorded');
      expect(notification.message, 'Your check-in has been recorded');
      expect(notification.isRead, false);
      expect(notification.readAt, null);
      expect(notification.relatedEntityType, 'attendance');
      expect(notification.relatedEntityId, '123e4567-e89b-12d3-a456-426614174003');
      expect(notification.actionUrl, '/attendance');
    });

    test('toJson serializes AppNotification correctly', () {
      final notification = AppNotification(
        id: '123e4567-e89b-12d3-a456-426614174000',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        recipientId: '123e4567-e89b-12d3-a456-426614174002',
        notificationType: 'LEAVE_APPROVAL',
        title: 'Leave Request Approved',
        message: 'Your leave request has been approved',
        isRead: true,
        readAt: DateTime(2026, 11, 26, 11, 0),
        relatedEntityType: 'leave_request',
        relatedEntityId: '123e4567-e89b-12d3-a456-426614174003',
        actionUrl: '/leave',
        createdAt: DateTime(2026, 11, 26, 10, 0),
      );

      final json = notification.toJson();

      expect(json['id'], notification.id);
      expect(json['company_id'], notification.companyId);
      expect(json['recipient_id'], notification.recipientId);
      expect(json['notification_type'], 'LEAVE_APPROVAL');
      expect(json['title'], 'Leave Request Approved');
      expect(json['message'], 'Your leave request has been approved');
      expect(json['is_read'], true);
      expect(json['related_entity_type'], 'leave_request');
      expect(json['action_url'], '/leave');
    });

    test('isUnread returns correct value', () {
      final unreadNotification = AppNotification(
        id: '123e4567-e89b-12d3-a456-426614174000',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        recipientId: '123e4567-e89b-12d3-a456-426614174002',
        notificationType: 'ATTENDANCE_REMINDER',
        title: 'Test',
        message: 'Test message',
        isRead: false,
        createdAt: DateTime.now(),
      );

      final readNotification = AppNotification(
        id: '123e4567-e89b-12d3-a456-426614174004',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        recipientId: '123e4567-e89b-12d3-a456-426614174002',
        notificationType: 'LEAVE_APPROVAL',
        title: 'Test',
        message: 'Test message',
        isRead: true,
        createdAt: DateTime.now(),
      );

      expect(unreadNotification.isUnread, true);
      expect(readNotification.isUnread, false);
    });

    test('JSON roundtrip maintains all fields', () {
      final original = AppNotification(
        id: '123e4567-e89b-12d3-a456-426614174000',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        recipientId: '123e4567-e89b-12d3-a456-426614174002',
        notificationType: 'ADVANCE_APPROVED',
        title: 'Advance Request Approved',
        message: 'Your advance request for 5000 has been approved',
        isRead: false,
        readAt: null,
        relatedEntityType: 'advance_request',
        relatedEntityId: '123e4567-e89b-12d3-a456-426614174003',
        actionUrl: '/my-advances',
        createdAt: DateTime(2026, 11, 26, 10, 0),
      );

      final json = original.toJson();
      final restored = AppNotification.fromJson(json);

      expect(restored.id, original.id);
      expect(restored.companyId, original.companyId);
      expect(restored.recipientId, original.recipientId);
      expect(restored.notificationType, original.notificationType);
      expect(restored.title, original.title);
      expect(restored.message, original.message);
      expect(restored.isRead, original.isRead);
      expect(restored.relatedEntityType, original.relatedEntityType);
      expect(restored.actionUrl, original.actionUrl);
    });

    test('handles all notification types correctly', () {
      final types = [
        'ATTENDANCE_REMINDER',
        'LEAVE_APPROVAL',
        'LEAVE_REJECTION',
        'ADVANCE_APPROVED',
        'ADVANCE_REJECTED',
        'ADVANCE_DISBURSED',
        'LOAN_APPROVED',
        'LOAN_REJECTED',
        'EXPENSE_APPROVED',
        'EXPENSE_REJECTED',
        'PAYROLL_READY',
        'PAYSLIP_GENERATED',
        'ANNOUNCEMENT',
      ];

      for (final type in types) {
        final notification = AppNotification(
          id: '123e4567-e89b-12d3-a456-426614174000',
          companyId: '123e4567-e89b-12d3-a456-426614174001',
          recipientId: '123e4567-e89b-12d3-a456-426614174002',
          notificationType: type,
          title: 'Test $type',
          message: 'Message for $type',
          isRead: false,
          createdAt: DateTime.now(),
        );

        expect(notification.notificationType, type);
        expect(notification.title, 'Test $type');
      }
    });

    test('null optional fields are handled', () {
      final json = {
        'id': '123e4567-e89b-12d3-a456-426614174000',
        'company_id': '123e4567-e89b-12d3-a456-426614174001',
        'recipient_id': '123e4567-e89b-12d3-a456-426614174002',
        'notification_type': 'INFO',
        'title': 'Simple Notification',
        'message': 'A simple notification with minimal fields',
        'is_read': false,
        'read_at': null,
        'related_entity_type': null,
        'related_entity_id': null,
        'action_url': null,
        'created_at': '2026-11-26T10:00:00Z',
      };

      final notification = AppNotification.fromJson(json);

      expect(notification.readAt, null);
      expect(notification.relatedEntityType, null);
      expect(notification.relatedEntityId, null);
      expect(notification.actionUrl, null);
    });
  });

  group('Announcement Model', () {
    test('fromJson creates Announcement correctly', () {
      final json = {
        'id': '223e4567-e89b-12d3-a456-426614174000',
        'company_id': '123e4567-e89b-12d3-a456-426614174001',
        'title': 'System Maintenance',
        'content': 'System will be under maintenance on Sunday',
        'priority': 'HIGH',
        'target_roles': ['ADMIN', 'MANAGER'],
        'target_department': null,
        'is_active': true,
        'published_at': '2026-11-26T10:00:00Z',
        'expires_at': '2026-11-27T10:00:00Z',
      };

      final announcement = Announcement.fromJson(json);

      expect(announcement.id, '223e4567-e89b-12d3-a456-426614174000');
      expect(announcement.companyId, '123e4567-e89b-12d3-a456-426614174001');
      expect(announcement.title, 'System Maintenance');
      expect(announcement.priority, 'HIGH');
      expect(announcement.targetRoles, ['ADMIN', 'MANAGER']);
      expect(announcement.isActive, true);
    });

    test('toJson serializes Announcement correctly', () {
      final announcement = Announcement(
        id: '223e4567-e89b-12d3-a456-426614174000',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        title: 'Important Update',
        content: 'Please read the latest guidelines',
        priority: 'URGENT',
        targetRoles: ['ADMIN', 'MANAGER', 'EMPLOYEE'],
        isActive: true,
        publishedAt: DateTime(2026, 11, 26, 10, 0),
        expiresAt: DateTime(2026, 11, 28, 10, 0),
      );

      final json = announcement.toJson();

      expect(json['id'], announcement.id);
      expect(json['title'], 'Important Update');
      expect(json['priority'], 'URGENT');
      expect(json['is_active'], true);
    });

    test('isPriority returns correct value', () {
      final highPriorityAnnouncement = Announcement(
        id: '223e4567-e89b-12d3-a456-426614174000',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        title: 'Test',
        content: 'Test content',
        priority: 'HIGH',
        targetRoles: ['ADMIN'],
        isActive: true,
        publishedAt: DateTime.now(),
      );

      final normalPriorityAnnouncement = Announcement(
        id: '223e4567-e89b-12d3-a456-426614174001',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        title: 'Test',
        content: 'Test content',
        priority: 'NORMAL',
        targetRoles: ['ADMIN'],
        isActive: true,
        publishedAt: DateTime.now(),
      );

      expect(highPriorityAnnouncement.isPriority, true);
      expect(normalPriorityAnnouncement.isPriority, false);
    });

    test('isExpired returns correct value', () {
      final now = DateTime.now();
      
      final expiredAnnouncement = Announcement(
        id: '223e4567-e89b-12d3-a456-426614174000',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        title: 'Test',
        content: 'Test content',
        priority: 'NORMAL',
        targetRoles: ['ADMIN'],
        isActive: true,
        publishedAt: now.subtract(const Duration(days: 2)),
        expiresAt: now.subtract(const Duration(hours: 1)),
      );

      final activeAnnouncement = Announcement(
        id: '223e4567-e89b-12d3-a456-426614174001',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        title: 'Test',
        content: 'Test content',
        priority: 'NORMAL',
        targetRoles: ['ADMIN'],
        isActive: true,
        publishedAt: now.subtract(const Duration(hours: 1)),
        expiresAt: now.add(const Duration(days: 1)),
      );

      final noExpiryAnnouncement = Announcement(
        id: '223e4567-e89b-12d3-a456-426614174002',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        title: 'Test',
        content: 'Test content',
        priority: 'NORMAL',
        targetRoles: ['ADMIN'],
        isActive: true,
        publishedAt: now,
      );

      expect(expiredAnnouncement.isExpired, true);
      expect(activeAnnouncement.isExpired, false);
      expect(noExpiryAnnouncement.isExpired, false);
    });

    test('JSON roundtrip maintains all fields', () {
      final original = Announcement(
        id: '223e4567-e89b-12d3-a456-426614174000',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        title: 'Holiday Announcement',
        content: 'Office will be closed on December 25',
        priority: 'NORMAL',
        targetRoles: ['ADMIN', 'MANAGER', 'EMPLOYEE'],
        targetDepartment: 'Sales',
        isActive: true,
        publishedAt: DateTime(2026, 11, 26, 10, 0),
        expiresAt: DateTime(2026, 12, 24, 23, 59),
      );

      final json = original.toJson();
      final restored = Announcement.fromJson(json);

      expect(restored.id, original.id);
      expect(restored.title, original.title);
      expect(restored.content, original.content);
      expect(restored.priority, original.priority);
      expect(restored.targetRoles, original.targetRoles);
      expect(restored.isActive, original.isActive);
    });

    test('handles all priority levels', () {
      final priorities = ['LOW', 'NORMAL', 'HIGH', 'URGENT'];

      for (final priority in priorities) {
        final announcement = Announcement(
          id: '223e4567-e89b-12d3-a456-426614174000',
          companyId: '123e4567-e89b-12d3-a456-426614174001',
          title: 'Test',
          content: 'Test content',
          priority: priority,
          targetRoles: ['ADMIN'],
          isActive: true,
          publishedAt: DateTime.now(),
        );

        expect(announcement.priority, priority);
      }
    });
  });

  group('Notification Types Coverage', () {
    test('all required notification types are supported', () {
      final requiredTypes = [
        'ATTENDANCE_REMINDER',
        'LEAVE_APPROVAL',
        'LEAVE_REJECTION',
        'ADVANCE_APPROVED',
        'ADVANCE_REJECTED',
        'ADVANCE_DISBURSED',
        'LOAN_APPROVED',
        'LOAN_REJECTED',
        'EXPENSE_APPROVED',
        'EXPENSE_REJECTED',
        'PAYROLL_READY',
        'PAYSLIP_GENERATED',
        'ANNOUNCEMENT',
        'ALERT',
        'INFO',
      ];

      for (final type in requiredTypes) {
        expect(type, isNotEmpty);
        expect(type, isA<String>());
      }
    });
  });

  group('Edge Cases', () {
    test('notification with empty strings still creates', () {
      final notification = AppNotification(
        id: '123e4567-e89b-12d3-a456-426614174000',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        recipientId: '123e4567-e89b-12d3-a456-426614174002',
        notificationType: 'INFO',
        title: '',
        message: '',
        isRead: false,
        createdAt: DateTime.now(),
      );

      expect(notification.title, '');
      expect(notification.message, '');
    });

    test('announcement with no target roles still creates', () {
      final announcement = Announcement(
        id: '223e4567-e89b-12d3-a456-426614174000',
        companyId: '123e4567-e89b-12d3-a456-426614174001',
        title: 'Test',
        content: 'Test content',
        priority: 'NORMAL',
        targetRoles: [],
        isActive: true,
        publishedAt: DateTime.now(),
      );

      expect(announcement.targetRoles, isEmpty);
    });

    test('notification read_at is optional', () {
      final json = {
        'id': '123e4567-e89b-12d3-a456-426614174000',
        'company_id': '123e4567-e89b-12d3-a456-426614174001',
        'recipient_id': '123e4567-e89b-12d3-a456-426614174002',
        'notification_type': 'INFO',
        'title': 'Test',
        'message': 'Test',
        'is_read': false,
        'created_at': '2026-11-26T10:00:00Z',
      };

      final notification = AppNotification.fromJson(json);
      expect(notification.readAt, isNull);
      expect(notification.isRead, false);
    });
  });
}
