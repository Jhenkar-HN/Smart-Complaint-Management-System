class Building {
  final int buildingId;
  final String name;
  final int totalFloors;
  final bool hasLift;

  Building({
    required this.buildingId,
    required this.name,
    required this.totalFloors,
    required this.hasLift,
  });

  factory Building.fromJson(Map<String, dynamic> json) {
    return Building(
      buildingId: json['building_id'] as int,
      name: json['name'] as String? ?? '',
      totalFloors: json['total_floors'] as int? ?? 1,
      hasLift: json['has_lift'] as bool? ?? false,
    );
  }
}

class Floor {
  final int floorId;
  final int buildingId;
  final int floorNo;

  Floor({
    required this.floorId,
    required this.buildingId,
    required this.floorNo,
  });

  factory Floor.fromJson(Map<String, dynamic> json) {
    return Floor(
      floorId: json['floor_id'] as int,
      buildingId: json['building_id'] as int,
      floorNo: json['floor_no'] as int,
    );
  }

  String get displayName => floorNo == 0 ? 'Ground Floor (0)' : 'Floor $floorNo';
}

class Room {
  final int roomId;
  final int floorId;
  final String roomNo;
  final String name;
  final String type;
  final int? capacity;
  final int? inchargeId;
  final String? inchargeName;

  Room({
    required this.roomId,
    required this.floorId,
    required this.roomNo,
    required this.name,
    required this.type,
    this.capacity,
    this.inchargeId,
    this.inchargeName,
  });

  factory Room.fromJson(Map<String, dynamic> json) {
    return Room(
      roomId: json['room_id'] as int,
      floorId: json['floor_id'] as int,
      roomNo: json['room_no'] as String? ?? '',
      name: json['name'] as String? ?? '',
      type: json['type'] as String? ?? 'classroom',
      capacity: json['capacity'] as int?,
      inchargeId: json['incharge_id'] as int?,
      inchargeName: json['incharge_name'] as String?,
    );
  }

  String get displayName => '$name ($roomNo)';
}

class Asset {
  final int assetId;
  final int roomId;
  final String name;
  final String category;
  final String workingStatus;

  Asset({
    required this.assetId,
    required this.roomId,
    required this.name,
    required this.category,
    required this.workingStatus,
  });

  factory Asset.fromJson(Map<String, dynamic> json) {
    return Asset(
      assetId: json['asset_id'] as int,
      roomId: json['room_id'] as int,
      name: json['name'] as String? ?? '',
      category: json['category'] as String? ?? '',
      workingStatus: json['working_status'] as String? ?? 'working',
    );
  }
}

