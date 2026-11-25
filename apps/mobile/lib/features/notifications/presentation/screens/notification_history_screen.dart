import 'package:flutter/material.dart';
import '../../data/models/notification_model.dart';
import '../../data/services/notification_service.dart';
import '../../../workspace/domain/models.dart';

class NotificationHistoryScreen extends StatefulWidget {
  final String companyId;
  final Membership membership;
  final NotificationService service;

  const NotificationHistoryScreen({
    super.key,
    required this.companyId,
    required this.membership,
    required this.service,
  });

  @override
  State<NotificationHistoryScreen> createState() =>
      _NotificationHistoryScreenState();
}

class _NotificationHistoryScreenState extends State<NotificationHistoryScreen> {
  late ScrollController _scrollController;
  late Future<List<AppNotification>> _notificationsFuture;
  int _currentPage = 0;
  static const int _pageSize = 50;
  List<AppNotification> _allNotifications = [];
  bool _hasMore = true;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    _notificationsFuture = _loadMore();
  }

  Future<List<AppNotification>> _loadMore() async {
    try {
      final notifications = await widget.service.getNotifications(
        companyId: widget.companyId,
        limit: _pageSize,
        offset: _currentPage * _pageSize,
      );

      if (notifications.isEmpty || notifications.length < _pageSize) {
        _hasMore = false;
      }

      _allNotifications.addAll(notifications);
      return _allNotifications;
    } catch (e) {
      rethrow;
    }
  }

  void _onScroll() {
    if (_scrollController.position.pixels ==
        _scrollController.position.maxScrollExtent) {
      if (_hasMore) {
        setState(() {
          _currentPage++;
          _notificationsFuture = _loadMore();
        });
      }
    }
  }

  String _getNotificationIcon(String type) {
    switch (type) {
      case 'ATTENDANCE_REMINDER':
        return '📍';
      case 'LEAVE_APPROVAL':
        return '✅';
      case 'LEAVE_REJECTION':
        return '❌';
      case 'ADVANCE_APPROVED':
      case 'ADVANCE_DISBURSED':
        return '💰';
      case 'ADVANCE_REJECTED':
        return '❌';
      case 'LOAN_APPROVED':
        return '🏦';
      case 'LOAN_REJECTED':
        return '❌';
      case 'EXPENSE_APPROVED':
        return '✅';
      case 'EXPENSE_REJECTED':
        return '❌';
      case 'PAYROLL_READY':
      case 'PAYSLIP_GENERATED':
        return '📊';
      case 'ANNOUNCEMENT':
        return '📢';
      default:
        return 'ℹ️';
    }
  }

  Color _getNotificationColor(String type) {
    switch (type) {
      case 'ATTENDANCE_REMINDER':
        return Colors.blue;
      case 'LEAVE_APPROVAL':
      case 'ADVANCE_APPROVED':
      case 'ADVANCE_DISBURSED':
      case 'LOAN_APPROVED':
      case 'EXPENSE_APPROVED':
        return Colors.green;
      case 'LEAVE_REJECTION':
      case 'ADVANCE_REJECTED':
      case 'LOAN_REJECTED':
      case 'EXPENSE_REJECTED':
        return Colors.red;
      case 'PAYROLL_READY':
      case 'PAYSLIP_GENERATED':
        return Colors.purple;
      case 'ANNOUNCEMENT':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification History'),
        elevation: 0,
      ),
      body: FutureBuilder<List<AppNotification>>(
        future: _notificationsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              _allNotifications.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Failed to load history'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() {
                      _allNotifications.clear();
                      _currentPage = 0;
                      _hasMore = true;
                      _notificationsFuture = _loadMore();
                    }),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }

          if (_allNotifications.isEmpty) {
            return const Center(child: Text('No notifications in history'));
          }

          return ListView.builder(
            controller: _scrollController,
            itemCount: _allNotifications.length +
                (_hasMore ? 1 : 0), // Add loading indicator if more items
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemBuilder: (context, index) {
              // Loading indicator at the end
              if (index == _allNotifications.length) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(),
                );
              }

              final notification = _allNotifications[index];
              return NotificationHistoryCard(
                notification: notification,
                icon: _getNotificationIcon(notification.notificationType),
                color: _getNotificationColor(notification.notificationType),
              );
            },
          );
        },
      ),
    );
  }
}

class NotificationHistoryCard extends StatelessWidget {
  final AppNotification notification;
  final String icon;
  final Color color;

  const NotificationHistoryCard({
    super.key,
    required this.notification,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      elevation: 0,
      color: notification.isRead ? Colors.grey[50] : Colors.white,
      child: ListTile(
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withOpacity(0.1),
          ),
          child: Center(
            child: Text(
              icon,
              style: const TextStyle(fontSize: 24),
            ),
          ),
        ),
        title: Text(
          notification.title,
          style: TextStyle(
            fontWeight: notification.isRead ? FontWeight.w500 : FontWeight.bold,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 4),
            Text(
              notification.message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatDateTime(notification.createdAt),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.grey,
                      ),
                ),
                if (notification.isRead)
                  Text(
                    'Read at ${_formatDateTime(notification.readAt ?? notification.createdAt)}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Colors.green,
                        ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}
