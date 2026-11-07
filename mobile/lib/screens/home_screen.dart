import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/complaint.dart';
import '../providers/auth_provider.dart';
import '../providers/complaints_provider.dart';
import '../services/api_service.dart';
import 'admin_management_screen.dart';
import 'analytics_dashboard_screen.dart';
import 'complaint_detail_screen.dart';
import 'create_complaint_screen.dart';
import 'notifications_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<String> _statusFilters = ['all', 'registered', 'assigned', 'in_progress', 'resolved', 'closed', 'reopened'];
  int _unreadNotifications = 0;
  int _selectedScopeTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ComplaintsProvider>().fetchComplaints();
      _fetchUnreadCount();
    });
  }

  Future<void> _fetchUnreadCount() async {
    try {
      final notifications = await ApiService.getNotifications();
      if (mounted) {
        setState(() {
          _unreadNotifications = notifications.where((n) => !n.read).length;
        });
      }
    } catch (_) {}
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

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final complaintsProv = context.watch<ComplaintsProvider>();
    final user = auth.user;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Smart Campus Portal', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            if (user != null)
              Text(
                '${user.name} (${user.role.toUpperCase()})',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
              ),
          ],
        ),
        actions: [
          if (user != null && user.isAdmin)
            IconButton(
              icon: const Icon(Icons.admin_panel_settings_outlined),
              tooltip: 'Admin Management',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminManagementScreen()),
                );
              },
            ),
          if (user != null && user.canViewAnalytics)
            IconButton(
              icon: const Icon(Icons.bar_chart_rounded),
              tooltip: 'Analytics & Reports',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AnalyticsDashboardScreen()),
                );
              },
            ),
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_outlined),
                tooltip: 'Notifications',
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                  );
                  _fetchUnreadCount();
                },
              ),
              if (_unreadNotifications > 0)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    child: Text(
                      '$_unreadNotifications',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () {
              complaintsProv.fetchComplaints();
              _fetchUnreadCount();
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () => auth.logout(),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: Column(
            children: [
              // User Role Banner
              if (user != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  color: Colors.indigo.shade50,
                  child: Row(
                    children: [
                      Icon(
                        user.isStaff
                            ? Icons.engineering
                            : user.isAuthority
                                ? Icons.verified_user
                                : user.isAdmin
                                    ? Icons.admin_panel_settings
                                    : Icons.person,
                        size: 18,
                        color: Colors.indigo.shade800,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          user.isStaff
                              ? 'Assigned Maintenance Tasks View'
                              : user.isAuthority
                                  ? 'Campus Authority / Escalations Overview'
                                  : user.isAdmin
                                      ? 'System Administrator Overview'
                                      : 'My Registered Complaints',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.indigo.shade900,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.indigo.shade200,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          user.identifier,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.indigo.shade900),
                        ),
                      ),
                    ],
                  ),
                ),

              // Scope Tabs for Faculty / Authority / Admin
              if (user != null && (user.isFaculty || user.isAuthority || user.isAdmin))
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            setState(() => _selectedScopeTab = 0);
                            complaintsProv.setScope(myRooms: false, escalated: false);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: _selectedScopeTab == 0 ? Colors.indigo : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Center(
                              child: Text(
                                'All Complaints',
                                style: TextStyle(
                                  color: _selectedScopeTab == 0 ? Colors.white : Colors.black87,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            setState(() => _selectedScopeTab = 1);
                            if (user.isFaculty) {
                              complaintsProv.setScope(myRooms: true, escalated: false);
                            } else {
                              complaintsProv.setScope(myRooms: false, escalated: true);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: _selectedScopeTab == 1
                                  ? (user.isFaculty ? Colors.indigo : Colors.red.shade700)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!user.isFaculty) ...[
                                    Icon(
                                      Icons.warning_amber_rounded,
                                      size: 14,
                                      color: _selectedScopeTab == 1 ? Colors.white : Colors.red,
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Text(
                                    user.isFaculty ? 'My Lab/Room' : 'Escalated',
                                    style: TextStyle(
                                      color: _selectedScopeTab == 1
                                          ? Colors.white
                                          : (user.isFaculty ? Colors.black87 : Colors.red.shade800),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // Filter Chips Carousel
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _statusFilters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final status = _statusFilters[i];
                    final isSelected = (complaintsProv.statusFilter ?? 'all') == status;
                    return FilterChip(
                      label: Text(status[0].toUpperCase() + status.substring(1)),
                      selected: isSelected,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? Colors.white : Colors.black87,
                      ),
                      selectedColor: Colors.indigo,
                      checkmarkColor: Colors.white,
                      onSelected: (_) => complaintsProv.setStatusFilter(status),
                    );
                  },
                ),
              ),

              // Complaints List
              Expanded(
                child: complaintsProv.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : complaintsProv.complaints.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.inbox_outlined, size: 48, color: Colors.grey.shade400),
                                const SizedBox(height: 12),
                                Text(
                                  'No complaints found for this filter.',
                                  style: TextStyle(color: Colors.grey.shade600, fontSize: 15),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: complaintsProv.complaints.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (ctx, i) {
                              final item = complaintsProv.complaints[i];
                              return _complaintCard(item);
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: user != null && user.canCreateComplaint
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.add),
              label: const Text('New Complaint'),
              onPressed: () async {
                final created = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CreateComplaintScreen()),
                );
                if (created == true) {
                  complaintsProv.fetchComplaints();
                }
              },
            )
          : null,
    );
  }

  Widget _complaintCard(Complaint c) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ComplaintDetailScreen(complaintId: c.complaintId),
            ),
          );
          if (mounted) {
            context.read<ComplaintsProvider>().fetchComplaints();
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top tags row: the tags wrap onto a second line when they don't fit beside the date
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '#${c.complaintId}',
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 12),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: _getStatusColor(c.status).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            c.status.toUpperCase(),
                            style: TextStyle(
                              color: _getStatusColor(c.status),
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: _getPriorityColor(c.priority).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            c.priority.toUpperCase(),
                            style: TextStyle(
                              color: _getPriorityColor(c.priority),
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        if (c.isEscalated)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.red.shade100,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.warning, size: 10, color: Colors.red),
                                const SizedBox(width: 2),
                                Text(
                                  'ESCALATED L${c.escalationLevel}',
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.red),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    c.createdAt.split('T').first,
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Description
              Text(
                c.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 10),

              // Location & Staff info
              Row(
                children: [
                  Icon(Icons.room, size: 14, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${c.buildingName} • ${c.roomName} (${c.roomNo})',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              // On its own line, so it never squeezes the room name out of view
              if (c.staffName != null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.engineering, size: 14, color: Colors.teal.shade700),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        c.staffName!,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.teal.shade800),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

