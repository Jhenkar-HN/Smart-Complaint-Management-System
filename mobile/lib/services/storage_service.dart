import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const _tokenKey = 'jwt_token';
  static const _userKey = 'user_data';

  static bool useInMemoryForTesting = false;
  static final Map<String, String> _inMemoryMap = {};

  static const _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    webOptions: WebOptions(
      dbName: 'campus_complaints_db',
      publicKey: 'campus_complaints_key',
    ),
  );

  static Future<void> saveToken(String token) async {
    if (useInMemoryForTesting) {
      _inMemoryMap[_tokenKey] = token;
      return;
    }
    try {
      await _secureStorage.write(key: _tokenKey, value: token);
    } catch (e) {
      debugPrint('SecureStorage write error, falling back to SharedPreferences: $e');
    }
    // Also save in SharedPreferences for seamless fallback on web
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
    } catch (_) {}
  }

  static Future<String?> getToken() async {
    if (useInMemoryForTesting) {
      return _inMemoryMap[_tokenKey];
    }
    try {
      final token = await _secureStorage.read(key: _tokenKey);
      if (token != null && token.isNotEmpty) return token;
    } catch (e) {
      debugPrint('SecureStorage read error, using SharedPreferences fallback: $e');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_tokenKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveUserData(String userJson) async {
    if (useInMemoryForTesting) {
      _inMemoryMap[_userKey] = userJson;
      return;
    }
    try {
      await _secureStorage.write(key: _userKey, value: userJson);
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userKey, userJson);
    } catch (_) {}
  }

  static Future<String?> getUserData() async {
    if (useInMemoryForTesting) {
      return _inMemoryMap[_userKey];
    }
    try {
      final data = await _secureStorage.read(key: _userKey);
      if (data != null && data.isNotEmpty) return data;
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_userKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearAll() async {
    if (useInMemoryForTesting) {
      _inMemoryMap.clear();
      return;
    }
    try {
      await _secureStorage.deleteAll();
    } catch (_) {}
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
      await prefs.remove(_userKey);
    } catch (_) {}
  }
}

