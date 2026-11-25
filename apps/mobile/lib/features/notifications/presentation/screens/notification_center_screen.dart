import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/models/notification_model.dart';
import '../../data/services/notification_service.dart';
import '../../../workspace/domain/models.dart';

class NotificationCenterScreen extends StatefulWidget {
  final String companyId;
  final Membership membership;
  final NotificationService service;

  const NotificationCenterScreen({
    super.key,
    required this.companyId,
    required this.membership,
    required this.service,
  });

  @override
  State<NotificationCenterScreen> createState() => _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  late Future<int> _unreadCountFuture;
  late Future<List<AppNotification>> _notificationsFuture;
  String _selectedFilter = 'ALL';

  static const List<String> _notificationTypes = [
    'ALL',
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

  @override
  void initState() {
    super.initState();
    _unreadCountFuture = widget.service.getUnreadCount(
      companyId: widget.companyId,
    );
    _notificationsFuture = widget.service.getNotifications(
      companyId: widget.companyId,
    );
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

  Future<void> _markAsRead(AppNotification notification) async {
    if (!notification.isRead) {
      await widget.service.markAsRead(
        companyId: widget.companyId,
        notificationId: notification.id,
      );
      setState(() {
        _notificationsFuture = widget.service.getNotifications(
          companyId: widget.companyId,
        );
        _unreadCountFuture = widget.service.getUnreadCount(
          companyId: widget.companyId,
        );
      });
    }
    
    // Navigate to related resource if available
    if (notification.actionUrl != null) {
      context.push(notification.actionUrl!);
    }
  }

  Future<void> _markAllAsRead() async {
    await widget.service.markAllAsRead(companyId: widget.companyId);
    setState(() {
      _notificationsFuture = widget.service.getNotifications(
        companyId: widget.companyId,
      );
      _unreadCountFuture = widget.service.getUnreadCount(
        companyId: widget.companyId,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: FutureBuilder<int>(
                future: _unreadCountFuture,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox.shrink();
                  final count = snapshot.data ?? 0;
                  if (count == 0) return const SizedBox.shrink();
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.red,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      count.toString(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ..._notificationTypes.map((type) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FilterChip(
                      label: Text(
                        type == 'ALL' ? 'All' : type.replaceAll('_', ' '),
                        style: TextStyle(
                          fontSize: 12,
                          color: _selectedFilter == type
                              ? Colors.white
                              : Colors.grey[800],
                        ),
                      ),
                      selected: _selectedFilter == type,
                      onSelected: (selected) {
                        setState(() => _selectedFilter = type);
                      },
                      backgroundColor: Colors.grey[200],
                      selectedColor: _getNotificationColor(type),
                    ),
                  );
                }),
              ],
            ),
          ),
          // Mark all as read button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Notifications',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                TextButton(
                  onPressed: _markAllAsRead,
                  child: const Text('Mark all as read'),
                ),
              ],
            ),
          ),
          // Notifications list
          Expanded(
            child: FutureBuilder<List<AppNotification>>(
              future: _notificationsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Failed to load notifications'),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => setState(() {
                            _notificationsFuture =
                                widget.service.getNotifications(
                              companyId: widget.companyId,
                            );
                          }),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }

                final notifications = snapshot.data ?? [];
                final filtered = _selectedFilter == 'ALL'
                    ? notifications
                    : notifications
                        .where((n) => n.notificationType == _selectedFilter)
                        .toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('No notifications'),
                        const SizedBox(height: 8),
                        Text(
                          'You\'re all caught up!',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: filtered.length,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  itemBuilder: (context, index) {
                    final notification = filtered[index];
                    return Dismissible(
                      key: ValueKey(notification.id),
                      direction: DismissDirection.endToStart,
                      onDismissed: (_) async {
                        await _markAsRead(notification);
                      },
                      child: NotificationCard(
                        notification: notification,
                        icon: _getNotificationIcon(notification.notificationType),
                        color: _getNotificationColor(notification.notificationType),
                        onTap: () => _markAsRead(notification),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class NotificationCard extends StatelessWidget {
  final AppNotification notification;
  final String icon;
  final Color color;
  final VoidCallback onTap;

  const NotificationCard({
    super.key,
    required this.notification,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      elevation: notification.isRead ? 0 : 2,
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
            Text(
              _formatTime(notification.createdAt),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Colors.grey,
                  ),
            ),
          ],
        ),
        trailing: notification.isRead
            ? null
            : Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                ),
              ),
        onTap: onTap,
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    } else {
      return '${dateTime.day}/${dateTime.month}/${dateTime.year}';
    }
  }
}
