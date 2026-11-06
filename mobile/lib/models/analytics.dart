class ComplaintStats {
  final int total;
  final int registered;
  final int assigned;
  final int inProgress;
  final int resolved;
  final int closed;
  final int reopened;
  final int escalated;

  ComplaintStats({
    required this.total,
    required this.registered,
    required this.assigned,
    required this.inProgress,
    required this.resolved,
    required this.closed,
    required this.reopened,
    required this.escalated,
  });

  factory ComplaintStats.fromJson(Map<String, dynamic> json) {
    return ComplaintStats(
      total: json['total'] as int? ?? 0,
      registered: json['registered'] as int? ?? 0,
      assigned: json['assigned'] as int? ?? 0,
      inProgress: json['in_progress'] as int? ?? 0,
      resolved: json['resolved'] as int? ?? 0,
      closed: json['closed'] as int? ?? 0,
      reopened: json['reopened'] as int? ?? 0,
      escalated: json['escalated'] as int? ?? 0,
    );
  }
}

class BuildingStat {
  final int buildingId;
  final String buildingName;
  final int totalComplaints;
  final int openComplaints;
  final double? avgResolutionHours;

  BuildingStat({
    required this.buildingId,
    required this.buildingName,
    required this.totalComplaints,
    required this.openComplaints,
    this.avgResolutionHours,
  });

  factory BuildingStat.fromJson(Map<String, dynamic> json) {
    return BuildingStat(
      buildingId: json['building_id'] as int? ?? 0,
      buildingName: json['building_name'] as String? ?? '',
      totalComplaints: json['total_complaints'] as int? ?? 0,
      openComplaints: json['open_complaints'] as int? ?? 0,
      avgResolutionHours: (json['avg_resolution_hours'] as num?)?.toDouble(),
    );
  }
}

class RoomStat {
  final String roomName;
  final String buildingName;
  final int totalComplaints;
  final int openComplaints;

  RoomStat({
    required this.roomName,
    required this.buildingName,
    required this.totalComplaints,
    required this.openComplaints,
  });

  factory RoomStat.fromJson(Map<String, dynamic> json) {
    return RoomStat(
      roomName: json['room_name'] as String? ?? '',
      buildingName: json['building_name'] as String? ?? '',
      totalComplaints: json['total_complaints'] as int? ?? 0,
      openComplaints: json['open_complaints'] as int? ?? 0,
    );
  }
}

class StaffWorkload {
  final int userId;
  final String staffName;
  final int activeComplaints;
  final int resolvedComplaints;
  final int closedComplaints;
  final double? avgResolutionHours;

  StaffWorkload({
    required this.userId,
    required this.staffName,
    required this.activeComplaints,
    required this.resolvedComplaints,
    required this.closedComplaints,
    this.avgResolutionHours,
  });

  factory StaffWorkload.fromJson(Map<String, dynamic> json) {
    return StaffWorkload(
      userId: json['user_id'] as int? ?? 0,
      staffName: json['staff_name'] as String? ?? '',
      activeComplaints: json['active_complaints'] as int? ?? 0,
      resolvedComplaints: json['resolved_complaints'] as int? ?? 0,
      closedComplaints: json['closed_complaints'] as int? ?? 0,
      avgResolutionHours: (json['avg_resolution_hours'] as num?)?.toDouble(),
    );
  }
}

class RecurringFault {
  final int assetId;
  final String assetName;
  final String roomName;
  final String buildingName;
  final int complaintCount;
  final String lastComplaintDate;
  final int openComplaintCount;

  RecurringFault({
    required this.assetId,
    required this.assetName,
    required this.roomName,
    required this.buildingName,
    required this.complaintCount,
    required this.lastComplaintDate,
    required this.openComplaintCount,
  });

  factory RecurringFault.fromJson(Map<String, dynamic> json) {
    return RecurringFault(
      assetId: json['asset_id'] as int? ?? 0,
      assetName: json['asset_name'] as String? ?? '',
      roomName: json['room_name'] as String? ?? '',
      buildingName: json['building_name'] as String? ?? '',
      complaintCount: json['complaint_count'] as int? ?? 0,
      lastComplaintDate: json['last_complaint_date']?.toString() ?? '',
      openComplaintCount: json['open_complaint_count'] as int? ?? 0,
    );
  }
}

