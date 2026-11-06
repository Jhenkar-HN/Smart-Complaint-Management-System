import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiConfig {
  static const _prefsKey = 'api_base_url';
  static const defaultPort = 8000;

  /// Set from the login screen's gear icon. On a physical phone this is
  /// the laptop's Wi-Fi IP with port 8000. Saved, so it survives restarting the app.
  static String? customBaseUrl;

  static String get baseUrl {
    if (customBaseUrl != null && customBaseUrl!.isNotEmpty) {
      return customBaseUrl!;
    }
    if (kIsWeb) {
      // In web browser (Chrome), connect to localhost
      return 'http://localhost:8000';
    } else {
      // In Android emulator, 10.0.2.2 maps to host localhost
      return 'http://10.0.2.2:8000';
    }
  }

  /// Read the saved server URL. Call once before the app starts.
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      customBaseUrl = prefs.getString(_prefsKey);
    } catch (e) {
      debugPrint('Could not read saved server URL: $e');
    }
  }

  /// Save a server URL. An empty value goes back to the default.
  static Future<void> saveCustomBaseUrl(String input) async {
    customBaseUrl = normalize(input);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (customBaseUrl == null) {
        await prefs.remove(_prefsKey);
      } else {
        await prefs.setString(_prefsKey, customBaseUrl!);
      }
    } catch (e) {
      debugPrint('Could not save server URL: $e');
    }
  }

  /// Accepts what people actually type: "192.168.1.5", "192.168.1.5:8000",
  /// "http://192.168.1.5:8000/". Adds http:// and port 8000 when they are missing.
  static String? normalize(String input) {
    var url = input.trim();
    if (url.isEmpty) return null;
    if (!url.contains('://')) url = 'http://$url';
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host.isNotEmpty && !uri.hasPort && uri.scheme == 'http') {
      url = '${uri.scheme}://${uri.host}:$defaultPort${uri.path}';
    }
    return url;
  }

  static String photoUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    final cleanPath = path.replaceAll('\\', '/');
    final formatted = cleanPath.startsWith('/') ? cleanPath.substring(1) : cleanPath;
    return '$baseUrl/$formatted';
  }
}
