import 'package:flutter/foundation.dart';

class ApiConfig {
  // Override if running on physical device with custom LAN IP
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

  static String photoUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    final cleanPath = path.replaceAll('\\', '/');
    final formatted = cleanPath.startsWith('/') ? cleanPath.substring(1) : cleanPath;
    return '$baseUrl/$formatted';
  }
}

