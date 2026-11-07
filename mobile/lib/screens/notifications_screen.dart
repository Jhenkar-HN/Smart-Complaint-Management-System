import 'package:flutter/material.dart';
import '../models/notification_item.dart';
import '../services/api_service.dart';
import 'complaint_detail_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<NotificationItem> _notifications = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchNotifications();
  }

  Future<void> _fetchNotifications() async {
    setState(() => _isLoading = true);
    final items = await ApiService.getNotifications();
    if (mounted) {
      setState(() {
        _notifications = items;
        _isLoading = false;
      });
    }
  }

  IconData _getIcon(String type) {
    switch (type.toLowerCase()) {
      case 'assignment':
        return Icons.assignment_ind_outlined;
      case 'status_change':
        return Icons.sync_rounded;
      case 'escalation':
        return Icons.warning_amber_rounded;
      case 'feedback':
        return Icons.rate_review_outlined;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  Color _getColor(String type) {
    switch (type.toLowerCase()) {
      case 'assignment':
        return Colors.blue;
      case 'status_change':
        return Colors.teal;
      case 'escalation':
        return Colors.red;
      case 'feedback':
        return Colors.amber.shade800;
      default:
        return Colors.indigo;
    }
  }

  Future<void> _handleNotificationTap(NotificationItem item) async {
    if (!item.read) {
      await ApiService.markNotificationRead(item.id);
      _fetchNotifications();
    }
    if (item.complaintId != null && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ComplaintDetailScreen(complaintId: item.complaintId!),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh Notifications',
            onPressed: _fetchNotifications,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _fetchNotifications,
              child: _notifications.isEmpty
                  ? Center(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          Icon(Icons.notifications_off_outlined, size: 64, color: Colors.grey.shade400),
                          const SizedBox(height: 16),
                          Center(
                            child: Text(
                              'No notifications yet',
                              style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Center(
                            child: Text(
                              'Pull down to check for new alerts',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      itemCount: _notifications.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final notif = _notifications[index];
                        final color = _getColor(notif.type);
                        final isUnread = !notif.read;

                        return Card(
                          elevation: isUnread ? 2 : 0,
                          color: isUnread ? Colors.white : Colors.grey.shade50,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: isUnread ? color.withValues(alpha: 0.3) : Colors.grey.shade200,
                              width: isUnread ? 1.5 : 1,
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _handleNotificationTap(notif),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor: color.withValues(alpha: 0.15),
                                    child: Icon(_getIcon(notif.type), color: color, size: 20),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                notif.title,
                                                style: TextStyle(
                                                  fontWeight: isUnread ? FontWeight.bold : FontWeight.w600,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ),
                                            if (isUnread)
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: color,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          notif.message,
                                          style: TextStyle(fontSize: 13, color: Colors.grey.shade800),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                notif.createdAt.isNotEmpty
                                                    ? notif.createdAt.split('T').first
                                                    : '',
                                                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                                              ),
                                            ),
                                            if (notif.complaintId != null)
                                              Text(
                                                'Complaint #${notif.complaintId}',
                                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

