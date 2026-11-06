class NotificationItem {
  final String id;
  final int userId;
  final int? complaintId;
  final String title;
  final String message;
  final String type;
  final bool read;
  final String createdAt;

  NotificationItem({
    required this.id,
    required this.userId,
    this.complaintId,
    required this.title,
    required this.message,
    required this.type,
    required this.read,
    required this.createdAt,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      userId: json['user_id'] as int? ?? 0,
      complaintId: json['complaint_id'] as int?,
      title: json['title'] as String? ?? 'Notification',
      message: json['message'] as String? ?? '',
      type: json['type'] as String? ?? 'general',
      read: json['read'] as bool? ?? false,
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

