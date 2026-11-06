import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/user.dart';
import '../services/api_service.dart';
import '../services/push_service.dart';
import '../services/storage_service.dart';

class AuthProvider extends ChangeNotifier {
  AppUser? _user;
  bool _isLoading = true;
  bool _isInitializing = true;
  String? _errorMessage;

  AppUser? get user => _user;
  bool get isLoading => _isLoading;

  /// True only while the app checks for a saved session at startup.
  bool get isInitializing => _isInitializing;
  bool get isAuthenticated => _user != null;
  String? get errorMessage => _errorMessage;

  AuthProvider() {
    checkAuth();
  }

  Future<void> checkAuth() async {
    _isLoading = true;
    notifyListeners();

    try {
      final token = await StorageService.getToken();
      if (token != null && token.isNotEmpty) {
        // Try to fetch latest user info
        final user = await ApiService.getCurrentUser();
        if (user != null) {
          _user = user;
          PushService.registerToken();
        } else {
          // If offline/server issue, try cached user data
          final cachedData = await StorageService.getUserData();
          if (cachedData != null) {
            _user = AppUser.fromJson(jsonDecode(cachedData));
          }
        }
      }
    } catch (e) {
      debugPrint('Auth check error: $e');
    }

    _isLoading = false;
    _isInitializing = false;
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final result = await ApiService.login(email, password);
    _isLoading = false;

    if (result['success'] == true) {
      _user = result['user'] as AppUser;
      notifyListeners();
      PushService.registerToken();
      return true;
    } else {
      _errorMessage = result['error'] as String? ?? 'Invalid credentials';
      notifyListeners();
      return false;
    }
  }

  void setUserForTesting(AppUser? user) {
    _user = user;
    _isLoading = false;
    _isInitializing = false;
    notifyListeners();
  }

  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String identifier,
    required String role,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final result = await ApiService.register(
      name: name,
      email: email,
      identifier: identifier,
      role: role,
      password: password,
    );
    _isLoading = false;

    if (result['success'] != true) {
      _errorMessage = result['error'] as String? ?? 'Registration failed';
    }
    notifyListeners();
    return result;
  }

  Future<void> logout() async {
    await PushService.unregisterToken();
    await StorageService.clearAll();
    _user = null;
    notifyListeners();
  }
}

