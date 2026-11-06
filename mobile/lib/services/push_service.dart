import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'api_service.dart';

/// Registers this device for push notifications through Firebase Cloud Messaging.
///
/// Firebase is optional. Without android/app/google-services.json, Firebase.initializeApp fails,
/// that failure is caught, and the app keeps working with the in-app notification list only.
class PushService {
  /// Lets foreground pushes show a SnackBar from anywhere in the app.
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static Future<void>? _initialized;
  static bool _available = false;

  /// Safe to call on every platform. Does nothing where FCM is not set up.
  static Future<void> init() => _initialized ??= _init();

  static Future<void> _init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await Firebase.initializeApp();
      await FirebaseMessaging.instance.requestPermission();

      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        ApiService.registerDeviceToken(token, 'android');
      });

      // Android shows pushes in the tray only when the app is in the background
      FirebaseMessaging.onMessage.listen((message) {
        final notification = message.notification;
        if (notification != null) {
          messengerKey.currentState?.showSnackBar(
            SnackBar(content: Text('${notification.title ?? 'Notification'}: ${notification.body ?? ''}')),
          );
        }
      });

      _available = true;
    } catch (e) {
      debugPrint('Push notifications are not set up, using in-app notifications only: $e');
    }
  }

  /// Tell the server this device belongs to the user who just logged in.
  static Future<void> registerToken() async {
    final token = await _currentToken();
    if (token != null) {
      await ApiService.registerDeviceToken(token, 'android');
    }
  }

  /// Stop pushes to this device. Call before the auth token is cleared on logout.
  static Future<void> unregisterToken() async {
    final token = await _currentToken();
    if (token != null) {
      await ApiService.removeDeviceToken(token);
    }
  }

  static Future<String?> _currentToken() async {
    if (_initialized == null) return null;
    await _initialized;
    if (!_available) return null;
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      debugPrint('Could not get FCM token: $e');
      return null;
    }
  }
}
