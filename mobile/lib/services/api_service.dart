import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../config.dart';
import '../models/user.dart';
import '../models/campus.dart';
import '../models/complaint.dart';
import '../models/analytics.dart';
import '../models/nlp_result.dart';
import '../models/notification_item.dart';
import 'storage_service.dart';

/// Gives every request a time limit, so an unreachable server fails instead of hanging.
class TimeoutClient extends http.BaseClient {
  TimeoutClient(this._inner, {this.timeout = const Duration(seconds: 30)});

  final http.Client _inner;
  final Duration timeout;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => _inner.send(request).timeout(timeout);
}

class ApiService {
  static http.Client client = TimeoutClient(http.Client());

  // A wrong IP address on a phone otherwise hangs for about a minute before failing
  static const _connectTimeout = Duration(seconds: 8);

  static String get _unreachableMessage =>
      'Cannot reach the server at ${ApiConfig.baseUrl}. Check the server URL and your Wi-Fi.';

  static Future<Map<String, String>> _headers({bool needsAuth = true}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (needsAuth) {
      final token = await StorageService.getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  /// Complaint photos are served only to authorized users, so images need the token too.
  static Future<Map<String, String>> imageHeaders() async {
    final token = await StorageService.getToken();
    return token != null && token.isNotEmpty ? {'Authorization': 'Bearer $token'} : const {};
  }

  // --- AUTH ---
  static Future<Map<String, dynamic>> login(String email, String password) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/auth/login');
    try {
      final response = await client
          .post(
            url,
            headers: await _headers(needsAuth: false),
            body: jsonEncode({'email': email.trim(), 'password': password}),
          )
          .timeout(_connectTimeout);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final token = data['access_token'] as String;
        final userJson = jsonEncode(data['user']);
        await StorageService.saveToken(token);
        await StorageService.saveUserData(userJson);
        return {'success': true, 'user': AppUser.fromJson(data['user'])};
      } else {
        final err = jsonDecode(response.body);
        final msg = err['detail'] ?? 'Login failed (${response.statusCode})';
        return {'success': false, 'error': msg.toString()};
      }
    } catch (e) {
      debugPrint('login error: $e');
      return {
        'success': false,
        'error': 'Cannot reach the server at ${ApiConfig.baseUrl}. Check the server URL (gear icon, top right).',
      };
    }
  }

  /// Used by the server URL dialog. Returns null if the server answers, otherwise the problem.
  static Future<String?> testConnection(String baseUrl) async {
    try {
      final response = await client.get(Uri.parse('$baseUrl/health')).timeout(_connectTimeout);
      final data = jsonDecode(response.body);
      if (data is Map && data['mysql'] == true) return null;
      return 'Server responded, but its database is not ready (HTTP ${response.statusCode}).';
    } catch (e) {
      return 'No response from $baseUrl. Check the IP address, the Wi-Fi network and the firewall rule.';
    }
  }

  static Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String identifier,
    required String role,
    required String password,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/auth/register');
    try {
      final response = await client.post(
        url,
        headers: await _headers(needsAuth: false),
        body: jsonEncode({
          'name': name.trim(),
          'email': email.trim(),
          'identifier': identifier.trim(),
          'role': role.toLowerCase().trim(),
          'password': password,
        }),
      ).timeout(_connectTimeout);

      if (response.statusCode == 201) {
        return {'success': true, 'message': 'Registration successful'};
      } else {
        final err = jsonDecode(response.body);
        final msg = err['detail'] ?? 'Registration failed (${response.statusCode})';
        return {'success': false, 'error': msg.toString()};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<AppUser?> getCurrentUser() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/auth/me');
    try {
      final response = await client.get(url, headers: await _headers()).timeout(_connectTimeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final user = AppUser.fromJson(data);
        await StorageService.saveUserData(jsonEncode(data));
        return user;
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        // Token expired or account disabled: forget the session and show the login screen
        await StorageService.clearAll();
      }
    } catch (e) {
      debugPrint('getCurrentUser error: $e');
    }
    return null;
  }

  // --- PUSH DEVICE TOKENS ---
  static Future<void> registerDeviceToken(String token, String platform) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/auth/device-token');
    try {
      await client.post(
        url,
        headers: await _headers(),
        body: jsonEncode({'token': token, 'platform': platform}),
      );
    } catch (e) {
      debugPrint('registerDeviceToken error: $e');
    }
  }

  static Future<void> removeDeviceToken(String token) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/auth/device-token');
    try {
      await client.delete(
        url,
        headers: await _headers(),
        body: jsonEncode({'token': token}),
      );
    } catch (e) {
      debugPrint('removeDeviceToken error: $e');
    }
  }

  // --- CAMPUS DATA ---
  static Future<List<Building>> getBuildings() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/campus/buildings');
    final response = await client.get(url, headers: await _headers());
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List;
      return list.map((e) => Building.fromJson(e)).toList();
    }
    return [];
  }

  static Future<List<Floor>> getFloors(int buildingId) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/campus/buildings/$buildingId/floors');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.map((e) => Floor.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint('getFloors error: $e');
    }
    return [];
  }

  static Future<List<Room>> getRooms(int floorId) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/campus/floors/$floorId/rooms');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.map((e) => Room.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint('getRooms error: $e');
    }
    return [];
  }

  static Future<List<Asset>> getAssets(int roomId) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/campus/rooms/$roomId/assets');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.map((e) => Asset.fromJson(e)).toList();
      }
    } catch (e) {
      debugPrint('getAssets error: $e');
    }
    return [];
  }

  // --- COMPLAINTS ---
  static Future<List<Complaint>> getComplaints({
    String? status,
    String? priority,
    bool? escalated,
    bool? myRooms,
    int limit = 100,
    int offset = 0,
  }) async {
    final queryParams = <String, String>{
      'limit': limit.toString(),
      'offset': offset.toString(),
    };
    if (status != null && status != 'all') queryParams['status_filter'] = status;
    if (priority != null && priority != 'all') queryParams['priority'] = priority;
    if (escalated == true) queryParams['escalated'] = 'true';
    if (myRooms == true) queryParams['my_rooms'] = 'true';

    final url = Uri.parse('${ApiConfig.baseUrl}/complaints').replace(queryParameters: queryParams);
    final response = await client.get(url, headers: await _headers());
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List;
      return list.map((e) => Complaint.fromJson(e)).toList();
    }
    return [];
  }

  static Future<Map<String, dynamic>?> getComplaintDetail(int complaintId) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/complaints/$complaintId');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final complaint = Complaint.fromJson(data['complaint']);
        final historyList = (data['status_history'] as List? ?? [])
            .map((e) => StatusHistoryItem.fromJson(e))
            .toList();
        final photosList = (data['photos'] as List? ?? [])
            .map((e) => ComplaintPhoto.fromJson(e))
            .toList();
        return {
          'complaint': complaint,
          'status_history': historyList,
          'photos': photosList,
        };
      }
    } catch (e) {
      debugPrint('getComplaintDetail error: $e');
    }
    return null;
  }

  static Future<Map<String, dynamic>> createComplaint({
    required int roomId,
    int? assetId,
    required String category,
    required String description,
    required String priority,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/complaints');
    final body = {
      'room_id': roomId,
      'asset_id': assetId,
      'category': category.toLowerCase(),
      'description': description.trim(),
      'priority': priority.toLowerCase(),
    };

    try {
      final response = await client.post(
        url,
        headers: await _headers(),
        body: jsonEncode(body),
      );

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return {'success': true, 'complaint': Complaint.fromJson(data)};
      } else {
        final err = jsonDecode(response.body);
        return {'success': false, 'error': err['detail'] ?? 'Failed to create complaint'};
      }
    } catch (e) {
      debugPrint('createComplaint error: $e');
      return {'success': false, 'error': _unreachableMessage};
    }
  }

  static Future<bool> uploadPhoto({
    required int complaintId,
    required Uint8List bytes,
    required String filename,
    required String photoType, // report, completion
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/complaints/upload-photo/$complaintId?photo_type=$photoType');
      final request = http.MultipartRequest('POST', url);

      final token = await StorageService.getToken();
      if (token != null) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      String ext = 'jpeg';
      if (filename.toLowerCase().endsWith('.png')) {
        ext = 'png';
      } else if (filename.toLowerCase().endsWith('.jpg') || filename.toLowerCase().endsWith('.jpeg')) {
        ext = 'jpeg';
      }

      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename,
          contentType: MediaType('image', ext),
        ),
      );

      final streamedResponse = await client.send(request);
      final response = await http.Response.fromStream(streamedResponse);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('uploadPhoto error: $e');
      return false;
    }
  }

  static Future<bool> updateStatus(int complaintId, String status, {String? remarks}) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/complaints/$complaintId/status');
    try {
      final response = await client.patch(
        url,
        headers: await _headers(),
        body: jsonEncode({
          'status': status.toLowerCase(),
          'remarks': remarks,
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('updateStatus error: $e');
      return false;
    }
  }

  static Future<bool> updatePriority(int complaintId, String priority) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/complaints/$complaintId/priority');
    try {
      final response = await client.patch(
        url,
        headers: await _headers(),
        body: jsonEncode({
          'priority': priority.toLowerCase().trim(),
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('updatePriority error: $e');
      return false;
    }
  }

  static Future<bool> assignComplaint(int complaintId, int staffId, {String? remarks}) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/complaints/$complaintId/assign');
    try {
      final response = await client.post(
        url,
        headers: await _headers(),
        body: jsonEncode({
          'staff_id': staffId,
          'remarks': remarks,
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('assignComplaint error: $e');
      return false;
    }
  }

  static Future<bool> submitFeedback({
    required int complaintId,
    required int rating,
    String? comment,
    required bool accept,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/complaints/$complaintId/feedback');
    try {
      final response = await client.post(
        url,
        headers: await _headers(),
        body: jsonEncode({
          'rating': rating,
          'comment': comment,
          'accept': accept,
        }),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('submitFeedback error: $e');
      return false;
    }
  }

  // --- NOTIFICATIONS ---
  static Future<List<NotificationItem>> getNotifications() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/notifications');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is List) {
          return decoded.map((e) => NotificationItem.fromJson(e)).toList();
        }
      }
    } catch (e) {
      debugPrint('getNotifications error: $e');
    }
    return [];
  }

  static Future<bool> markNotificationRead(String notificationId) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/notifications/$notificationId/read');
    try {
      final response = await client.patch(url, headers: await _headers());
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('markNotificationRead error: $e');
      return false;
    }
  }

  // --- NLP SUGGESTIONS ---
  static Future<NLPSuggestion?> getNLPSuggestion(String text) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/nlp/suggest');
    try {
      final response = await client.post(
        url,
        headers: await _headers(),
        body: jsonEncode({'text': text}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return NLPSuggestion.fromJson(data);
      }
    } catch (e) {
      debugPrint('getNLPSuggestion error: $e');
    }
    return null;
  }

  // --- ANALYTICS ---
  static Future<ComplaintStats?> getStats() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/analytics/stats');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        return ComplaintStats.fromJson(jsonDecode(response.body));
      }
    } catch (_) {}
    return null;
  }

  static Future<List<BuildingStat>> getBuildingStats() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/analytics/buildings');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.map((e) => BuildingStat.fromJson(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<List<RoomStat>> getRoomStats() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/analytics/rooms');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.map((e) => RoomStat.fromJson(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<List<StaffWorkload>> getStaffWorkload() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/analytics/staff-workload');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.map((e) => StaffWorkload.fromJson(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  static Future<List<RecurringFault>> getRecurringFaults() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/analytics/recurring-faults');
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.map((e) => RecurringFault.fromJson(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  // --- ADMIN MANAGEMENT ---
  static Future<List<Map<String, dynamic>>> getAdminUsers({String? role, String? search, String? status}) async {
    final queryParams = <String, String>{};
    if (role != null && role.isNotEmpty) queryParams['role'] = role;
    if (search != null && search.isNotEmpty) queryParams['search'] = search;
    if (status != null && status.isNotEmpty) queryParams['status_filter'] = status;

    final url = Uri.parse('${ApiConfig.baseUrl}/admin/users').replace(queryParameters: queryParams);
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('getAdminUsers error: $e');
    }
    return [];
  }

  static Future<bool> updateUserStatus(int userId, String status) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/admin/users/$userId/status');
    try {
      final response = await client.patch(
        url,
        headers: await _headers(),
        body: jsonEncode({'status': status}),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('updateUserStatus error: $e');
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> getAdminRooms({String? search}) async {
    final queryParams = <String, String>{};
    if (search != null && search.isNotEmpty) queryParams['search'] = search;

    final url = Uri.parse('${ApiConfig.baseUrl}/admin/rooms').replace(queryParameters: queryParams);
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('getAdminRooms error: $e');
    }
    return [];
  }

  static Future<bool> createRoom({
    required int floorId,
    required String roomNo,
    required String name,
    required String type,
    int capacity = 40,
    int? inchargeId,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/admin/rooms');
    try {
      final response = await client.post(
        url,
        headers: await _headers(),
        body: jsonEncode({
          'floor_id': floorId,
          'room_no': roomNo.trim(),
          'name': name.trim(),
          'type': type.toLowerCase(),
          'capacity': capacity,
          'incharge_id': inchargeId,
        }),
      );
      return response.statusCode == 201;
    } catch (e) {
      debugPrint('createRoom error: $e');
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> getAdminAssets({
    int? roomId,
    String? category,
    String? search,
    String? status,
  }) async {
    final queryParams = <String, String>{};
    if (roomId != null) queryParams['room_id'] = roomId.toString();
    if (category != null && category.isNotEmpty) queryParams['category'] = category;
    if (search != null && search.isNotEmpty) queryParams['search'] = search;
    if (status != null && status.isNotEmpty) queryParams['status_filter'] = status;

    final url = Uri.parse('${ApiConfig.baseUrl}/admin/assets').replace(queryParameters: queryParams);
    try {
      final response = await client.get(url, headers: await _headers());
      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List;
        return list.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      debugPrint('getAdminAssets error: $e');
    }
    return [];
  }

  static Future<bool> createAsset({
    required int roomId,
    required String name,
    required String category,
    String workingStatus = 'working',
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/admin/assets');
    try {
      final response = await client.post(
        url,
        headers: await _headers(),
        body: jsonEncode({
          'room_id': roomId,
          'name': name.trim(),
          'category': category.toLowerCase(),
          'working_status': workingStatus.toLowerCase(),
        }),
      );
      return response.statusCode == 201;
    } catch (e) {
      debugPrint('createAsset error: $e');
      return false;
    }
  }

  static Future<bool> updateAssetStatus(int assetId, String workingStatus) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/admin/assets/$assetId/status');
    try {
      final response = await client.patch(
        url,
        headers: await _headers(),
        body: jsonEncode({'working_status': workingStatus.toLowerCase()}),
      );
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('updateAssetStatus error: $e');
      return false;
    }
  }
}
