import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models/analytics.dart';
import '../models/complaint.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/photo_service.dart';

class ComplaintDetailScreen extends StatefulWidget {
  final int complaintId;

  const ComplaintDetailScreen({super.key, required this.complaintId});

  @override
  State<ComplaintDetailScreen> createState() => _ComplaintDetailScreenState();
}

class _ComplaintDetailScreenState extends State<ComplaintDetailScreen> {
  bool _isLoading = true;
  Complaint? _complaint;
  List<StatusHistoryItem> _history = [];
  List<ComplaintPhoto> _photos = [];
  Map<String, String> _imageHeaders = const {};

  @override
  void initState() {
    super.initState();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() => _isLoading = true);
    final data = await ApiService.getComplaintDetail(widget.complaintId);
    final imageHeaders = await ApiService.imageHeaders();
    if (data != null && mounted) {
      setState(() {
        _imageHeaders = imageHeaders;
        _complaint = data['complaint'] as Complaint;
        _history = data['status_history'] as List<StatusHistoryItem>;
        _photos = data['photos'] as List<ComplaintPhoto>;
        _isLoading = false;
      });
    } else {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'registered':
        return Colors.blue;
      case 'assigned':
        return Colors.orange;
      case 'in_progress':
        return Colors.purple;
      case 'resolved':
        return Colors.teal;
      case 'closed':
        return Colors.green;
      case 'reopened':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'high':
        return Colors.red;
      case 'medium':
        return Colors.amber.shade800;
      case 'low':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  // --- ACTIONS ---
  void _showAssignDialog() async {
    List<StaffWorkload> workloads = [];
    bool loadingWorkload = true;
    int? selectedStaffId = _complaint?.staffId;
    final remarksController = TextEditingController();

    try {
      workloads = await ApiService.getStaffWorkload();
    } catch (_) {}
    loadingWorkload = false;
    if (workloads.isNotEmpty && selectedStaffId == null) {
      selectedStaffId = workloads.first.userId;
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(_complaint?.staffName == null ? 'Assign Maintenance Staff' : 'Reassign Maintenance Staff'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Select staff member (workload shows active complaints):',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                if (loadingWorkload)
                  const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
                else if (workloads.isNotEmpty) ...[
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    value: workloads.any((w) => w.userId == selectedStaffId)
                        ? selectedStaffId
                        : workloads.first.userId,
                    decoration: const InputDecoration(
                      labelText: 'Staff Member',
                      border: OutlineInputBorder(),
                    ),
                    items: workloads.map((w) {
                      return DropdownMenuItem<int>(
                        value: w.userId,
                        child: Text(
                          '${w.staffName} (${w.activeComplaints} active)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedStaffId = val);
                    },
                  ),
                ] else ...[
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Staff User ID',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (val) => selectedStaffId = int.tryParse(val),
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  controller: remarksController,
                  decoration: const InputDecoration(
                    labelText: 'Assignment Remarks (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (selectedStaffId == null) return;
                Navigator.pop(ctx);
                final ok = await ApiService.assignComplaint(
                  widget.complaintId,
                  selectedStaffId!,
                  remarks: remarksController.text.trim(),
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok
                          ? (_complaint?.staffName == null ? 'Complaint assigned!' : 'Complaint reassigned!')
                          : 'Assignment failed'),
                    ),
                  );
                  _loadDetails();
                }
              },
              child: Text(_complaint?.staffName == null ? 'Assign' : 'Reassign'),
            ),
          ],
        ),
      ),
    );
  }

  void _showPriorityDialog() {
    String selectedPriority = _complaint?.priority ?? 'medium';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Change Priority'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<String>(
                title: const Text('Low', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                subtitle: const Text('Escalates after 168 hours'),
                value: 'low',
                groupValue: selectedPriority,
                onChanged: (val) => setDialogState(() => selectedPriority = val!),
              ),
              RadioListTile<String>(
                title: Text('Medium', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.amber.shade800)),
                subtitle: const Text('Escalates after 96 hours'),
                value: 'medium',
                groupValue: selectedPriority,
                onChanged: (val) => setDialogState(() => selectedPriority = val!),
              ),
              RadioListTile<String>(
                title: const Text('High', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                subtitle: const Text('Escalates after 48 hours'),
                value: 'high',
                groupValue: selectedPriority,
                onChanged: (val) => setDialogState(() => selectedPriority = val!),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final ok = await ApiService.updatePriority(widget.complaintId, selectedPriority);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok
                          ? 'Priority updated to ${selectedPriority.toUpperCase()}'
                          : 'Failed to update priority'),
                      backgroundColor: ok ? Colors.green : Colors.red,
                    ),
                  );
                  _loadDetails();
                }
              },
              child: const Text('Update Priority'),
            ),
          ],
        ),
      ),
    );
  }

  void _showStatusUpdateDialog() {
    String newStatus = _complaint!.status == 'assigned' ? 'in_progress' : 'resolved';
    final remarksController = TextEditingController();
    Uint8List? completionPhotoBytes;
    String? completionPhotoName;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Update Work Status'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  value: newStatus,
                  decoration: const InputDecoration(labelText: 'New Status', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'in_progress', child: Text('In Progress')),
                    DropdownMenuItem(value: 'resolved', child: Text('Resolved')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => newStatus = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: remarksController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Remarks / Work details',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Completion Photo (Optional):', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 6),
                if (completionPhotoBytes != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    // No infinite width here: AlertDialog measures its content, and that blanked the dialog
                    child: Image.memory(completionPhotoBytes!, height: 100, fit: BoxFit.contain),
                  ),
                ] else ...[
                  OutlinedButton.icon(
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Attach Completion Photo'),
                    onPressed: () async {
                      final picked = await pickComplaintPhoto(complaintPhotoPicker, ImageSource.gallery);
                      if (picked != null) {
                        final bytes = await picked.readAsBytes();
                        setDialogState(() {
                          completionPhotoBytes = bytes;
                          completionPhotoName = picked.name;
                        });
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final ok = await ApiService.updateStatus(
                  widget.complaintId,
                  newStatus,
                  remarks: remarksController.text.trim(),
                );
                var photoFailed = false;
                if (ok && completionPhotoBytes != null && completionPhotoName != null) {
                  photoFailed = !await ApiService.uploadPhoto(
                    complaintId: widget.complaintId,
                    bytes: completionPhotoBytes!,
                    filename: completionPhotoName!,
                    photoType: 'completion',
                  );
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(!ok
                          ? 'Update failed'
                          : photoFailed
                              ? 'Status updated to $newStatus, but the photo could not be uploaded.'
                              : 'Status updated to $newStatus'),
                    ),
                  );
                  _loadDetails();
                }
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  void _showFeedbackDialog() {
    int rating = 5;
    final commentController = TextEditingController();
    bool accept = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Resolution Feedback'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Rate the resolution quality:'),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (index) {
                    final star = index + 1;
                    return IconButton(
                      icon: Icon(
                        star <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
                        color: Colors.amber,
                        size: 32,
                      ),
                      onPressed: () => setDialogState(() => rating = star),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: commentController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Comments (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Decision:', style: TextStyle(fontWeight: FontWeight.bold)),
                RadioListTile<bool>(
                  title: const Text('Accept & Close (Satisfied)'),
                  subtitle: const Text('Marks complaint as CLOSED'),
                  value: true,
                  groupValue: accept,
                  onChanged: (val) => setDialogState(() => accept = val!),
                ),
                RadioListTile<bool>(
                  title: const Text('Reject & Reopen (Unresolved)'),
                  subtitle: const Text('Returns complaint to REOPENED status'),
                  value: false,
                  groupValue: accept,
                  onChanged: (val) => setDialogState(() => accept = val!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accept ? Colors.green : Colors.red,
              ),
              child: Text(accept ? 'Accept & Close' : 'Reject & Reopen', style: const TextStyle(color: Colors.white)),
              onPressed: () async {
                Navigator.pop(ctx);
                final ok = await ApiService.submitFeedback(
                  complaintId: widget.complaintId,
                  rating: rating,
                  comment: commentController.text.trim(),
                  accept: accept,
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok ? (accept ? 'Complaint closed!' : 'Complaint reopened!') : 'Feedback failed'),
                      backgroundColor: accept ? Colors.green : Colors.red,
                    ),
                  );
                  _loadDetails();
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = context.watch<AuthProvider>().user;

    return Scaffold(
      appBar: AppBar(
        title: Text('Complaint #${widget.complaintId}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadDetails,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _complaint == null
              ? const Center(child: Text('Complaint not found'))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 800),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        // Escalation Banner
                        if (_complaint!.isEscalated)
                          Container(
                            margin: const EdgeInsets.only(bottom: 16),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.shade100,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.red.shade400),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'ESCALATED (Level ${_complaint!.escalationLevel})',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.red.shade900,
                                        ),
                                      ),
                                      Text(
                                        'Overdue SLA escalation triggered by MySQL Event Scheduler.',
                                        style: TextStyle(fontSize: 12, color: Colors.red.shade800),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // Main Header Card
                        Card(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    // Status Badge
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: _getStatusColor(_complaint!.status).withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: _getStatusColor(_complaint!.status)),
                                      ),
                                      child: Text(
                                        _complaint!.status.toUpperCase(),
                                        style: TextStyle(
                                          color: _getStatusColor(_complaint!.status),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    // Priority Badge
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: _getPriorityColor(_complaint!.priority).withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: _getPriorityColor(_complaint!.priority)),
                                      ),
                                      child: Text(
                                        _complaint!.priority.toUpperCase(),
                                        style: TextStyle(
                                          color: _getPriorityColor(_complaint!.priority),
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    Chip(
                                      label: Text(_complaint!.categoryName.toUpperCase()),
                                      labelStyle: const TextStyle(fontSize: 10),
                                      padding: EdgeInsets.zero,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _complaint!.description,
                                  style: const TextStyle(fontSize: 16, height: 1.4),
                                ),
                                const Divider(height: 28),

                                // Location Details
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          _detailRow(Icons.apartment, 'Building', _complaint!.buildingName),
                                          _detailRow(Icons.meeting_room_outlined, 'Room', '${_complaint!.roomName} (${_complaint!.roomNo})'),
                                          if (_complaint!.assetName != null)
                                            _detailRow(Icons.devices, 'Asset', _complaint!.assetName!),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          _detailRow(Icons.person_outline, 'Reporter', _complaint!.reporterName),
                                          _detailRow(
                                            Icons.engineering_outlined,
                                            'Assigned Staff',
                                            _complaint!.staffName ?? 'Unassigned',
                                          ),
                                          _detailRow(Icons.calendar_today_outlined, 'Created', _complaint!.createdAt.split('T').first),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Rating / Feedback Card (if exists)
                        if (_complaint!.rating != null)
                          Card(
                            color: Colors.amber.shade50,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.star, color: Colors.amber, size: 24),
                                      const SizedBox(width: 8),
                                      Text(
                                        'User Feedback (${_complaint!.rating}/5 Stars)',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                    ],
                                  ),
                                  if (_complaint!.feedbackComment != null && _complaint!.feedbackComment!.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text('"${_complaint!.feedbackComment}"', style: const TextStyle(fontStyle: FontStyle.italic)),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 16),

                        // Action Buttons Bar
                        if (currentUser != null) ...[
                          if (currentUser.canAssign)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      icon: const Icon(Icons.assignment_ind),
                                      label: Text(_complaint!.staffName == null ? 'Assign Staff' : 'Reassign Staff'),
                                      style: ElevatedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 12),
                                        backgroundColor: Colors.indigo,
                                        foregroundColor: Colors.white,
                                      ),
                                      onPressed: _showAssignDialog,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    icon: const Icon(Icons.flag_outlined),
                                    label: const Text('Priority'),
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                                      backgroundColor: Colors.orange.shade800,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: _showPriorityDialog,
                                  ),
                                ],
                              ),
                            ),
                          if (currentUser.isStaff && (_complaint!.status == 'assigned' || _complaint!.status == 'in_progress'))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.update),
                                label: const Text('Update Status & Completion Photo'),
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  backgroundColor: Colors.teal,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: _showStatusUpdateDialog,
                              ),
                            ),
                          if (_complaint!.canFeedback && (currentUser.isStudent || currentUser.isFaculty || currentUser.isAdmin))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.rate_review),
                                label: const Text('Review Resolution & Provide Feedback'),
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  backgroundColor: Colors.amber.shade800,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: _showFeedbackDialog,
                              ),
                            ),
                        ],

                        // Photos Section
                        Card(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.photo_library_outlined, color: Colors.indigo),
                                    SizedBox(width: 8),
                                    Text('Attached Photos', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (_photos.isEmpty)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 8),
                                    child: Text('No photos attached to this complaint.', style: TextStyle(color: Colors.grey)),
                                  )
                                else
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 12,
                                    children: _photos.map((photo) {
                                      final url = ApiConfig.photoUrl(photo.filePath);
                                      return Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(8),
                                            child: Image.network(
                                              url,
                                              headers: _imageHeaders,
                                              width: 160,
                                              height: 120,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) => Container(
                                                width: 160,
                                                height: 120,
                                                color: Colors.grey.shade200,
                                                child: const Icon(Icons.broken_image, color: Colors.grey),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: photo.photoType == 'completion' ? Colors.green.shade100 : Colors.blue.shade100,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              photo.photoType.toUpperCase(),
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: photo.photoType == 'completion' ? Colors.green.shade800 : Colors.blue.shade800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    }).toList(),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Timeline / Status History (MySQL Audit Trail)
                        Card(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.timeline, color: Colors.indigo),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text('Lifecycle Audit Trail', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                if (_history.isEmpty)
                                  const Text('No status transitions recorded yet.', style: TextStyle(color: Colors.grey))
                                else
                                  ListView.separated(
                                    shrinkWrap: true,
                                    physics: const NeverScrollableScrollPhysics(),
                                    itemCount: _history.length,
                                    separatorBuilder: (_, __) => const Divider(height: 16),
                                    itemBuilder: (ctx, i) {
                                      final item = _history[i];
                                      return Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          CircleAvatar(
                                            radius: 12,
                                            backgroundColor: _getStatusColor(item.newStatus),
                                            child: const Icon(Icons.circle, size: 8, color: Colors.white),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${item.oldStatus ?? 'initial'} → ${item.newStatus}'.toUpperCase(),
                                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                                ),
                                                Text(
                                                  'By: ${item.changedByName} • ${item.changedAt.split('T').first}',
                                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                                ),
                                                if (item.remarks != null && item.remarks!.isNotEmpty)
                                                  Text(
                                                    'Remarks: ${item.remarks}',
                                                    style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.grey.shade600),
          const SizedBox(width: 6),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(color: Colors.black87, fontSize: 13),
                children: [
                  TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.bold)),
                  TextSpan(text: value),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
