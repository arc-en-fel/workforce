import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/notification_model.dart';

class NotificationService {
  final SupabaseClient _supabase;

  NotificationService(this._supabase);

  /// Get all notifications for the authenticated user
  Future<List<AppNotification>> getNotifications({
    required String companyId,
    int limit = 50,
    int offset = 0,
  }) async {
    final response = await _supabase
        .from('notifications')
        .select()
        .eq('company_id', companyId)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return (response as List).map((e) => AppNotification.fromJson(e)).toList();
  }

  /// Get unread notifications count
  Future<int> getUnreadCount({
    required String companyId,
  }) async {
    final response = await _supabase
        .from('notifications')
        .select('id', const FetchOptions(count: CountOption.exact))
        .eq('company_id', companyId)
        .eq('is_read', false);

    return response.count;
  }

  /// Get unread notifications
  Future<List<AppNotification>> getUnreadNotifications({
    required String companyId,
  }) async {
    final response = await _supabase
        .from('notifications')
        .select()
        .eq('company_id', companyId)
        .eq('is_read', false)
        .order('created_at', ascending: false);

    return (response as List).map((e) => AppNotification.fromJson(e)).toList();
  }

  /// Mark a notification as read
  Future<void> markAsRead({
    required String companyId,
    required String notificationId,
  }) async {
    await _supabase.rpc(
      'mark_notification_read_v1',
      params: {
        'p_company_id': companyId,
        'p_notification_id': notificationId,
      },
    );
  }

  /// Mark all notifications as read
  Future<int> markAllAsRead({
    required String companyId,
  }) async {
    final response = await _supabase.rpc(
      'mark_all_notifications_read_v1',
      params: {
        'p_company_id': companyId,
      },
    );

    return response['count_updated'] ?? 0;
  }

  /// Get announcements
  Future<List<Announcement>> getAnnouncements({
    required String companyId,
  }) async {
    final response = await _supabase
        .from('announcements')
        .select()
        .eq('company_id', companyId)
        .eq('is_active', true)
        .gt('expires_at', DateTime.now().toIso8601String())
        .order('priority', ascending: false)
        .order('published_at', ascending: false);

    return (response as List).map((e) => Announcement.fromJson(e)).toList();
  }

  /// Register device token for push notifications
  Future<void> registerDeviceToken({
    required String companyId,
    required String deviceId,
    required String token,
    required String platform,
  }) async {
    await _supabase.rpc(
      'register_device_token_v1',
      params: {
        'p_company_id': companyId,
        'p_device_id': deviceId,
        'p_token': token,
        'p_platform': platform,
      },
    );
  }

  /// Stream unread notification count changes (real-time)
  Stream<int> watchUnreadCount({
    required String companyId,
  }) {
    return _supabase
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('company_id', companyId)
        .eq('is_read', false)
        .map((notifications) => notifications.length);
  }
}
