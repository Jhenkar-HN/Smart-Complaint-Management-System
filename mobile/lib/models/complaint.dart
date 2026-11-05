class Complaint {
  final int complaintId;
  final String description;
  final String priority; // low, medium, high
  final String status; // registered, assigned, in_progress, resolved, closed, reopened
  final int escalationLevel;
  final String createdAt;
  final String updatedAt;
  final String? closedAt;
  final int reporterId;
  final String reporterName;
  final String reporterEmail;
  final int roomId;
  final String roomName;
  final String roomNo;
  final String buildingName;
  final int floorNo;
  final int? assetId;
  final String? assetName;
  final String categoryName;
  final int? staffId;
  final String? staffName;
  final String? staffEmail;
  final String? assignedAt;
  final String? assignmentRemarks;
  final int? rating;
  final String? feedbackComment;
  final String? feedbackGivenAt;

  Complaint({
    required this.complaintId,
    required this.description,
    required this.priority,
    required this.status,
    required this.escalationLevel,
    required this.createdAt,
    required this.updatedAt,
    this.closedAt,
    required this.reporterId,
    required this.reporterName,
    required this.reporterEmail,
    required this.roomId,
    required this.roomName,
    required this.roomNo,
    required this.buildingName,
    required this.floorNo,
    this.assetId,
    this.assetName,
    required this.categoryName,
    this.staffId,
    this.staffName,
    this.staffEmail,
    this.assignedAt,
    this.assignmentRemarks,
    this.rating,
    this.feedbackComment,
    this.feedbackGivenAt,
  });

  factory Complaint.fromJson(Map<String, dynamic> json) {
    return Complaint(
      complaintId: json['complaint_id'] as int,
      description: json['description'] as String? ?? '',
      priority: json['priority'] as String? ?? 'medium',
      status: json['status'] as String? ?? 'registered',
      escalationLevel: json['escalation_level'] as int? ?? 0,
      createdAt: json['created_at']?.toString() ?? '',
      updatedAt: json['updated_at']?.toString() ?? '',
      closedAt: json['closed_at']?.toString(),
      reporterId: json['reporter_id'] as int? ?? 0,
      reporterName: json['reporter_name'] as String? ?? '',
      reporterEmail: json['reporter_email'] as String? ?? '',
      roomId: json['room_id'] as int? ?? 0,
      roomName: json['room_name'] as String? ?? '',
      roomNo: json['room_no'] as String? ?? '',
      buildingName: json['building_name'] as String? ?? '',
      floorNo: json['floor_no'] as int? ?? 0,
      assetId: json['asset_id'] as int?,
      assetName: json['asset_name'] as String?,
      categoryName: json['category_name'] as String? ?? 'general',
      staffId: json['staff_id'] as int?,
      staffName: json['staff_name'] as String?,
      staffEmail: json['staff_email'] as String?,
      assignedAt: json['assigned_at']?.toString(),
      assignmentRemarks: json['assignment_remarks'] as String?,
      rating: json['rating'] as int?,
      feedbackComment: json['feedback_comment'] as String?,
      feedbackGivenAt: json['feedback_given_at']?.toString(),
    );
  }

  bool get isEscalated => escalationLevel > 0;
  bool get isResolved => status == 'resolved';
  bool get isClosed => status == 'closed';
  bool get isReopened => status == 'reopened';
  bool get canFeedback => isResolved;
}

class StatusHistoryItem {
  final int historyId;
  final String? oldStatus;
  final String newStatus;
  final int changedBy;
  final String changedByName;
  final String changedAt;
  final String? remarks;

  StatusHistoryItem({
    required this.historyId,
    this.oldStatus,
    required this.newStatus,
    required this.changedBy,
    required this.changedByName,
    required this.changedAt,
    this.remarks,
  });

  factory StatusHistoryItem.fromJson(Map<String, dynamic> json) {
    return StatusHistoryItem(
      historyId: json['history_id'] as int? ?? 0,
      oldStatus: json['old_status'] as String?,
      newStatus: json['new_status'] as String? ?? '',
      changedBy: json['changed_by'] as int? ?? 0,
      changedByName: json['changed_by_name'] as String? ?? '',
      changedAt: json['changed_at']?.toString() ?? '',
      remarks: json['remarks'] as String?,
    );
  }
}

class ComplaintPhoto {
  final String? photoId;
  final int complaintId;
  final String photoType; // report, completion
  final String filePath;
  final String uploadedAt;

  ComplaintPhoto({
    this.photoId,
    required this.complaintId,
    required this.photoType,
    required this.filePath,
    required this.uploadedAt,
  });

  factory ComplaintPhoto.fromJson(Map<String, dynamic> json) {
    return ComplaintPhoto(
      photoId: json['_id']?.toString() ?? json['photo_id']?.toString(),
      complaintId: json['complaint_id'] as int? ?? 0,
      photoType: json['photo_type'] as String? ?? 'report',
      filePath: json['file_path'] as String? ?? '',
      uploadedAt: json['uploaded_at']?.toString() ?? '',
    );
  }
}

