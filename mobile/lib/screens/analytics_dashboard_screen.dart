import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../models/analytics.dart';
import '../services/api_service.dart';

class AnalyticsDashboardScreen extends StatefulWidget {
  const AnalyticsDashboardScreen({super.key});

  @override
  State<AnalyticsDashboardScreen> createState() => _AnalyticsDashboardScreenState();
}

class _AnalyticsDashboardScreenState extends State<AnalyticsDashboardScreen> {
  bool _isLoading = true;
  ComplaintStats? _stats;
  List<BuildingStat> _buildingStats = [];
  List<RoomStat> _roomStats = [];
  List<StaffWorkload> _staffWorkloads = [];
  List<RecurringFault> _recurringFaults = [];

  @override
  void initState() {
    super.initState();
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    setState(() => _isLoading = true);
    try {
      final stats = await ApiService.getStats();
      final buildings = await ApiService.getBuildingStats();
      final rooms = await ApiService.getRoomStats();
      final staff = await ApiService.getStaffWorkload();
      final recurring = await ApiService.getRecurringFaults();

      if (mounted) {
        setState(() {
          _stats = stats;
          _buildingStats = buildings;
          _roomStats = rooms;
          _staffWorkloads = staff;
          _recurringFaults = recurring;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Campus Analytics & Reports'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAnalytics,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Overview Summary Cards
                    if (_stats != null) ...[
                      const Text(
                        'COMPLAINT METRICS OVERVIEW',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.8),
                      ),
                      const SizedBox(height: 10),
                      GridView.count(
                        crossAxisCount: MediaQuery.of(context).size.width > 600 ? 4 : 2,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        childAspectRatio: 1.6,
                        children: [
                          _statCard('Total Filed', _stats!.total.toString(), Colors.blue),
                          _statCard('Resolved', _stats!.resolved.toString(), Colors.teal),
                          _statCard('Closed', _stats!.closed.toString(), Colors.green),
                          _statCard('Escalated', _stats!.escalated.toString(), Colors.red),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Status Pie Chart
                    if (_stats != null && _stats!.total > 0) ...[
                      Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Status Distribution',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                height: 220,
                                child: PieChart(
                                  PieChartData(
                                    sectionsSpace: 3,
                                    centerSpaceRadius: 40,
                                    sections: [
                                      if (_stats!.registered > 0)
                                        PieChartSectionData(
                                          value: _stats!.registered.toDouble(),
                                          title: '${_stats!.registered}',
                                          color: Colors.blue,
                                          radius: 50,
                                          titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                      if (_stats!.assigned > 0)
                                        PieChartSectionData(
                                          value: _stats!.assigned.toDouble(),
                                          title: '${_stats!.assigned}',
                                          color: Colors.orange,
                                          radius: 50,
                                          titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                      if (_stats!.inProgress > 0)
                                        PieChartSectionData(
                                          value: _stats!.inProgress.toDouble(),
                                          title: '${_stats!.inProgress}',
                                          color: Colors.purple,
                                          radius: 50,
                                          titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                      if (_stats!.resolved > 0)
                                        PieChartSectionData(
                                          value: _stats!.resolved.toDouble(),
                                          title: '${_stats!.resolved}',
                                          color: Colors.teal,
                                          radius: 50,
                                          titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                      if (_stats!.closed > 0)
                                        PieChartSectionData(
                                          value: _stats!.closed.toDouble(),
                                          title: '${_stats!.closed}',
                                          color: Colors.green,
                                          radius: 50,
                                          titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                      if (_stats!.reopened > 0)
                                        PieChartSectionData(
                                          value: _stats!.reopened.toDouble(),
                                          title: '${_stats!.reopened}',
                                          color: Colors.red,
                                          radius: 50,
                                          titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 12,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: [
                                  _legendItem('Registered', Colors.blue),
                                  _legendItem('Assigned', Colors.orange),
                                  _legendItem('In Progress', Colors.purple),
                                  _legendItem('Resolved', Colors.teal),
                                  _legendItem('Closed', Colors.green),
                                  _legendItem('Reopened', Colors.red),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Building Open Complaints
                    if (_buildingStats.isNotEmpty) ...[
                      Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Complaints by Building (MySQL View)',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 12),
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _buildingStats.length,
                                separatorBuilder: (_, __) => const Divider(),
                                itemBuilder: (ctx, i) {
                                  final b = _buildingStats[i];
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const CircleAvatar(
                                      backgroundColor: Colors.indigo,
                                      child: Icon(Icons.business, color: Colors.white, size: 20),
                                    ),
                                    title: Text(b.buildingName, style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text(
                                      'Total: ${b.totalComplaints} complaints'
                                      '${b.avgResolutionHours == null ? '' : ' | Avg resolution: ${b.avgResolutionHours!.toStringAsFixed(1)} h'}',
                                    ),
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.orange.shade100,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        '${b.openComplaints} Open',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.orange.shade900,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Complaints per Room (busiest first)
                    if (_roomStats.isNotEmpty) ...[
                      Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Complaints by Room (MySQL View)',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 12),
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _roomStats.length > 10 ? 10 : _roomStats.length,
                                separatorBuilder: (_, __) => const Divider(),
                                itemBuilder: (ctx, i) {
                                  final r = _roomStats[i];
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(r.roomName, style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text(r.buildingName),
                                    trailing: Text(
                                      '${r.totalComplaints} total | ${r.openComplaints} open',
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Staff Workload
                    if (_staffWorkloads.isNotEmpty) ...[
                      Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Staff Workload Analysis (MySQL View)',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 12),
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _staffWorkloads.length,
                                separatorBuilder: (_, __) => const Divider(),
                                itemBuilder: (ctx, i) {
                                  final s = _staffWorkloads[i];
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: CircleAvatar(
                                      backgroundColor: Colors.teal.shade100,
                                      child: const Icon(Icons.handyman, color: Colors.teal),
                                    ),
                                    title: Text(s.staffName, style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text('Resolved: ${s.resolvedComplaints} | Closed: ${s.closedComplaints}'),
                                    trailing: Text(
                                      '${s.activeComplaints} Active',
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.purple),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Recurring Faults (3+ complaints)
                    if (_recurringFaults.isNotEmpty) ...[
                      Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.repeat, color: Colors.red),
                                  SizedBox(width: 8),
                                  // Expanded lets the long title wrap on narrow phones instead of overflowing
                                  Expanded(
                                    child: Text(
                                      'Recurring Faults (Assets with 3+ Complaints)',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _recurringFaults.length,
                                separatorBuilder: (_, __) => const Divider(),
                                itemBuilder: (ctx, i) {
                                  final f = _recurringFaults[i];
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(f.assetName, style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text('${f.buildingName} • ${f.roomName}'),
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: Colors.red.shade100,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        '${f.complaintCount} Faults',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.red.shade900,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                    ],
                  ],
                ),
              ),
            ),
    );
  }

  Widget _statCard(String label, String value, Color color) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _legendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

