import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/config.dart';
import 'package:mobile/main.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/providers/complaints_provider.dart';
import 'package:mobile/screens/login_screen.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/storage_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(AuthProvider auth, Widget home) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<ComplaintsProvider>(create: (_) => ComplaintsProvider()),
    ],
    child: MaterialApp(home: home),
  );
}

void main() {
  setUp(() {
    StorageService.useInMemoryForTesting = true;
    StorageService.clearAll();
    SharedPreferences.setMockInitialValues({});
    ApiConfig.customBaseUrl = null;
  });

  group('ApiConfig.normalize', () {
    test('adds scheme and port to a bare IP address', () {
      expect(ApiConfig.normalize('192.168.1.5'), 'http://192.168.1.5:8000');
    });
    test('keeps an explicit port', () {
      expect(ApiConfig.normalize('192.168.1.5:9000'), 'http://192.168.1.5:9000');
    });
    test('removes trailing slash and spaces', () {
      expect(ApiConfig.normalize('  http://192.168.1.5:8000/ '), 'http://192.168.1.5:8000');
    });
    test('empty input means use the default', () {
      expect(ApiConfig.normalize('   '), isNull);
    });
  });

  group('Saved server URL', () {
    test('survives an app restart', () async {
      await ApiConfig.saveCustomBaseUrl('10.0.0.7');
      ApiConfig.customBaseUrl = null; // what a fresh process starts with
      await ApiConfig.load();
      expect(ApiConfig.baseUrl, 'http://10.0.0.7:8000');
    });

    test('clearing it returns to the default', () async {
      await ApiConfig.saveCustomBaseUrl('10.0.0.7');
      await ApiConfig.saveCustomBaseUrl('');
      await ApiConfig.load();
      expect(ApiConfig.customBaseUrl, isNull);
    });

    test('photo URLs use the configured server', () async {
      await ApiConfig.saveCustomBaseUrl('10.0.0.7');
      expect(ApiConfig.photoUrl('uploads/abc.jpg'), 'http://10.0.0.7:8000/uploads/abc.jpg');
    });
  });

  group('Server unreachable', () {
    test('login returns a clear error instead of throwing', () async {
      ApiService.client = MockClient((_) async => throw http.ClientException('Network unreachable'));
      final result = await ApiService.login('a@b.c', 'x');
      expect(result['success'], isFalse);
      expect(result['error'], contains('Cannot reach the server'));
    });

    test('testConnection reports success and failure', () async {
      ApiService.client = MockClient((_) async => http.Response(jsonEncode({'status': 'healthy', 'mysql': true}), 200));
      expect(await ApiService.testConnection('http://x:8000'), isNull);

      ApiService.client = MockClient((_) async => throw http.ClientException('down'));
      expect(await ApiService.testConnection('http://x:8000'), contains('No response'));
    });

    testWidgets('failed login keeps the login screen, its values and shows the error', (tester) async {
      ApiService.client = MockClient(
        (_) async => http.Response(jsonEncode({'detail': 'Incorrect email or password'}), 401),
      );
      final auth = AuthProvider();
      auth.setUserForTesting(null);

      await tester.pumpWidget(_app(auth, const AuthGate()));
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, 'typed.by.user@rvce.edu.in');
      await tester.tap(find.text('Sign In'));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Incorrect email or password'), findsOneWidget);
      expect(find.text('typed.by.user@rvce.edu.in'), findsOneWidget);
      expect(auth.isAuthenticated, isFalse);
    });
  });

  test('expired session is cleared so the login screen appears', () async {
    await StorageService.saveToken('expired-token');
    ApiService.client = MockClient((_) async => http.Response('{"detail":"Could not validate credentials"}', 401));

    final auth = AuthProvider();
    await auth.checkAuth();

    expect(auth.isAuthenticated, isFalse);
    expect(await StorageService.getToken(), isNull);
  });
}
