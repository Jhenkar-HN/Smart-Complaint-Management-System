import 'package:flutter/material.dart';
import '../services/api_service.dart';

class AdminManagementScreen extends StatefulWidget {
  const AdminManagementScreen({super.key});

  @override
  State<AdminManagementScreen> createState() => _AdminManagementScreenState();
}

class _AdminManagementScreenState extends State<AdminManagementScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Users State
  List<Map<String, dynamic>> _users = [];
  bool _loadingUsers = true;
  String _userSearch = '';
  String? _userRoleFilter;

  // Rooms State
  List<Map<String, dynamic>> _rooms = [];
  bool _loadingRooms = true;
  String _roomSearch = '';

  // Assets State
  List<Map<String, dynamic>> _assets = [];
  bool _loadingAssets = true;
  String _assetSearch = '';
  String? _assetCategoryFilter;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadUsers();
    _loadRooms();
    _loadAssets();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // --- USERS ---
  Future<void> _loadUsers() async {
    setState(() => _loadingUsers = true);
    final users = await ApiService.getAdminUsers(
      role: _userRoleFilter,
      search: _userSearch,
    );
    if (mounted) {
      setState(() {
        _users = users;
        _loadingUsers = false;
      });
    }
  }

  Future<void> _toggleUserStatus(int userId, String currentStatus) async {
    final newStatus = currentStatus == 'active' ? 'inactive' : 'active';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${newStatus == 'active' ? 'Activate' : 'Deactivate'} User?'),
        content: Text('Are you sure you want to change user #$userId status to $newStatus?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: newStatus == 'active' ? Colors.green : Colors.red,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(newStatus == 'active' ? 'Activate' : 'Deactivate'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final ok = await ApiService.updateUserStatus(userId, newStatus);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('User #$userId is now $newStatus')),
        );
        _loadUsers();
      }
    }
  }

  // --- ROOMS ---
  Future<void> _loadRooms() async {
    setState(() => _loadingRooms = true);
    final rooms = await ApiService.getAdminRooms(search: _roomSearch);
    if (mounted) {
      setState(() {
        _rooms = rooms;
        _loadingRooms = false;
      });
    }
  }

  Future<void> _showAddRoomDialog() async {
    final buildings = await ApiService.getBuildings();
    if (buildings.isEmpty) return;

    int selectedBuildingId = buildings.first.buildingId;
    List<dynamic> floors = await ApiService.getFloors(selectedBuildingId);
    int selectedFloorId = floors.isNotEmpty ? floors.first.floorId : 1;

    final roomNoCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    String roomType = 'classroom';
    int capacity = 40;

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Add Campus Room'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: selectedBuildingId,
                  decoration: const InputDecoration(labelText: 'Building'),
                  items: buildings.map((b) => DropdownMenuItem(value: b.buildingId, child: Text(b.name))).toList(),
                  onChanged: (val) async {
                    if (val == null) return;
                    setDlgState(() => selectedBuildingId = val);
                    final fls = await ApiService.getFloors(val);
                    setDlgState(() {
                      floors = fls;
                      if (fls.isNotEmpty) selectedFloorId = fls.first.floorId;
                    });
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: selectedFloorId,
                  decoration: const InputDecoration(labelText: 'Floor'),
                  items: floors.map<DropdownMenuItem<int>>((f) => DropdownMenuItem(value: f.floorId as int, child: Text('Floor ${f.floorNo}'))).toList(),
                  onChanged: (val) {
                    if (val != null) setDlgState(() => selectedFloorId = val);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: roomNoCtrl,
                  decoration: const InputDecoration(labelText: 'Room Number (e.g. 101, L12)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Room Name (e.g. Lab 12, Classroom 101)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: roomType,
                  decoration: const InputDecoration(labelText: 'Room Type'),
                  items: const [
                    DropdownMenuItem(value: 'classroom', child: Text('Classroom')),
                    DropdownMenuItem(value: 'lab', child: Text('Laboratory')),
                    DropdownMenuItem(value: 'staffroom', child: Text('Staff Room')),
                    DropdownMenuItem(value: 'office', child: Text('Office')),
                    DropdownMenuItem(value: 'washroom', child: Text('Washroom')),
                    DropdownMenuItem(value: 'lift', child: Text('Lift')),
                    DropdownMenuItem(value: 'staircase', child: Text('Staircase')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDlgState(() => roomType = val);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Capacity'),
                  onChanged: (v) => capacity = int.tryParse(v) ?? 40,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (roomNoCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty) return;
                final ok = await ApiService.createRoom(
                  floorId: selectedFloorId,
                  roomNo: roomNoCtrl.text.trim(),
                  name: nameCtrl.text.trim(),
                  type: roomType,
                  capacity: capacity,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (ok) {
                  _loadRooms();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Room created successfully!')),
                  );
                }
              },
              child: const Text('Save Room'),
            ),
          ],
        ),
      ),
    );
  }

  // --- ASSETS ---
  Future<void> _loadAssets() async {
    setState(() => _loadingAssets = true);
    final assets = await ApiService.getAdminAssets(
      category: _assetCategoryFilter,
      search: _assetSearch,
    );
    if (mounted) {
      setState(() {
        _assets = assets;
        _loadingAssets = false;
      });
    }
  }

  Future<void> _showUpdateAssetStatusDialog(int assetId, String currentStatus) async {
    String newStatus = currentStatus;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Update Asset Status'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<String>(
                title: const Text('Working'),
                value: 'working',
                groupValue: newStatus,
                onChanged: (v) => setDlgState(() => newStatus = v!),
              ),
              RadioListTile<String>(
                title: const Text('Faulty'),
                value: 'faulty',
                groupValue: newStatus,
                onChanged: (v) => setDlgState(() => newStatus = v!),
              ),
              RadioListTile<String>(
                title: const Text('Under Repair'),
                value: 'under_repair',
                groupValue: newStatus,
                onChanged: (v) => setDlgState(() => newStatus = v!),
              ),
              RadioListTile<String>(
                title: const Text('Retired'),
                value: 'retired',
                groupValue: newStatus,
                onChanged: (v) => setDlgState(() => newStatus = v!),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final ok = await ApiService.updateAssetStatus(assetId, newStatus);
                if (ctx.mounted) Navigator.pop(ctx);
                if (ok) {
                  _loadAssets();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Asset status updated to $newStatus')),
                  );
                }
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddAssetDialog() async {
    final rooms = await ApiService.getAdminRooms();
    if (rooms.isEmpty) return;

    int selectedRoomId = rooms.first['room_id'] as int;
    final nameCtrl = TextEditingController();
    String category = 'equipment';
    String workingStatus = 'working';

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Add Campus Asset'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: selectedRoomId,
                  decoration: const InputDecoration(labelText: 'Room'),
                  items: rooms.take(40).map((r) {
                    return DropdownMenuItem<int>(
                      value: r['room_id'] as int,
                      child: Text('${r['name']} (${r['room_no']})', overflow: TextOverflow.ellipsis),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setDlgState(() => selectedRoomId = val);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Asset Name (e.g. Projector 3, AC Unit 2)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(value: 'electrical', child: Text('Electrical')),
                    DropdownMenuItem(value: 'network', child: Text('Network')),
                    DropdownMenuItem(value: 'equipment', child: Text('Equipment')),
                    DropdownMenuItem(value: 'furniture', child: Text('Furniture')),
                    DropdownMenuItem(value: 'plumbing', child: Text('Plumbing')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDlgState(() => category = val);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: workingStatus,
                  decoration: const InputDecoration(labelText: 'Initial Status'),
                  items: const [
                    DropdownMenuItem(value: 'working', child: Text('Working')),
                    DropdownMenuItem(value: 'faulty', child: Text('Faulty')),
                    DropdownMenuItem(value: 'under_repair', child: Text('Under Repair')),
                    DropdownMenuItem(value: 'retired', child: Text('Retired')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDlgState(() => workingStatus = val);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final ok = await ApiService.createAsset(
                  roomId: selectedRoomId,
                  name: nameCtrl.text.trim(),
                  category: category,
                  workingStatus: workingStatus,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (ok) {
                  _loadAssets();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Asset registered successfully!')),
                  );
                }
              },
              child: const Text('Register Asset'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Management'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.people_alt_outlined), text: 'Users'),
            Tab(icon: Icon(Icons.meeting_room_outlined), text: 'Rooms'),
            Tab(icon: Icon(Icons.devices_other_outlined), text: 'Assets'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildUsersTab(),
          _buildRoomsTab(),
          _buildAssetsTab(),
        ],
      ),
    );
  }

  Widget _buildUsersTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search users by name, email, ID...',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onChanged: (v) {
                    _userSearch = v;
                    _loadUsers();
                  },
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<String?>(
                value: _userRoleFilter,
                hint: const Text('Role'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('All Roles')),
                  ...['student', 'faculty', 'maintenance_staff', 'authority', 'admin'].map(
                    (r) => DropdownMenuItem(value: r, child: Text(r.toUpperCase())),
                  ),
                ],
                onChanged: (v) {
                  setState(() => _userRoleFilter = v);
                  _loadUsers();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: _loadingUsers
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _loadUsers,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    itemCount: _users.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (ctx, i) {
                      final u = _users[i];
                      final isActive = u['status'] == 'active';
                      return Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        child: ListTile(
                          title: Text(u['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text('${u['email']} • ID: ${u['identifier']} • ${u['role']?.toString().toUpperCase()}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Chip(
                                label: Text(
                                  isActive ? 'ACTIVE' : 'INACTIVE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isActive ? Colors.green.shade800 : Colors.red.shade800,
                                  ),
                                ),
                                backgroundColor: isActive ? Colors.green.shade50 : Colors.red.shade50,
                              ),
                              IconButton(
                                icon: Icon(
                                  isActive ? Icons.block_outlined : Icons.check_circle_outline,
                                  color: isActive ? Colors.red : Colors.green,
                                ),
                                tooltip: isActive ? 'Deactivate' : 'Activate',
                                onPressed: () => _toggleUserStatus(u['user_id'] as int, u['status'] as String),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildRoomsTab() {
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search rooms by name, number, building...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onChanged: (v) {
                _roomSearch = v;
                _loadRooms();
              },
            ),
          ),
          Expanded(
            child: _loadingRooms
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadRooms,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      itemCount: _rooms.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (ctx, i) {
                        final r = _rooms[i];
                        return Card(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          child: ListTile(
                            leading: CircleAvatar(
                              child: Text(r['room_no']?.toString() ?? ''),
                            ),
                            title: Text(r['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('${r['building_name']} • Floor ${r['floor_no']} • Type: ${r['type']} • Cap: ${r['capacity']}'),
                            trailing: r['incharge_name'] != null
                                ? Chip(label: Text('Incharge: ${r['incharge_name']}', style: const TextStyle(fontSize: 10)))
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddRoomDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Room'),
      ),
    );
  }

  Widget _buildAssetsTab() {
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search assets by name or room...',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onChanged: (v) {
                      _assetSearch = v;
                      _loadAssets();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String?>(
                  value: _assetCategoryFilter,
                  hint: const Text('Category'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All Categories')),
                    ...['electrical', 'network', 'equipment', 'furniture', 'plumbing'].map(
                      (c) => DropdownMenuItem(value: c, child: Text(c.toUpperCase())),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _assetCategoryFilter = v);
                    _loadAssets();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _loadingAssets
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _loadAssets,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      itemCount: _assets.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (ctx, i) {
                        final a = _assets[i];
                        final status = (a['working_status'] ?? 'working').toString();
                        Color statusColor = Colors.green;
                        if (status == 'faulty') statusColor = Colors.red;
                        if (status == 'under_repair') statusColor = Colors.orange;
                        if (status == 'retired') statusColor = Colors.grey;

                        return Card(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          child: ListTile(
                            title: Text(a['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('${a['room_name']} (${a['building_name']}) • Cat: ${a['category']}'),
                            trailing: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: statusColor),
                                foregroundColor: statusColor,
                              ),
                              onPressed: () => _showUpdateAssetStatusDialog(a['asset_id'] as int, status),
                              child: Text(status.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddAssetDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add Asset'),
      ),
    );
  }
}

