import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/models/campus.dart';
import 'package:mobile/models/user.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/screens/admin_management_screen.dart';
import 'package:mobile/screens/analytics_dashboard_screen.dart';
import 'package:mobile/screens/complaint_detail_screen.dart';
import 'package:mobile/screens/create_complaint_screen.dart';
import 'package:mobile/screens/home_screen.dart';
import 'package:mobile/screens/login_screen.dart';
import 'package:mobile/screens/notifications_screen.dart';
import 'package:mobile/screens/register_screen.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/storage_service.dart';

import 'screens_test.dart' show createTestApp, createTestMockClient;

/// A real phone showed "RIGHT OVERFLOWED" stripes on complaint cards and the room dropdown.
/// Every screen is opened at phone width with the longest real data. The test font is wider
/// than a real one, so this also covers phones set to a larger text size.
AuthProvider _user(String role) {
  return AuthProvider()
    ..setUserForTesting(AppUser(
      userId: 3,
      name: 'Ramesh Electrician',
      email: 'ramesh.m@rvce.edu.in',
      identifier: 'EMP-M-001',
      role: role,
      status: 'active',
    ));
}

MockClient _longDataClient() {
  final inner = createTestMockClient();
  return MockClient((request) async {
    final response = await inner.send(http.Request(request.method, request.url));
    final body = (await response.stream.bytesToString())
        .replaceAll('"escalation_level":0', '"escalation_level":2')
        .replaceAll('"status":"registered"', '"status":"in_progress"')
        .replaceAll('"Classroom 101"', '"Classroom Building Floor 0 Staircase"')
        .replaceAll('"101"', '"C0ST"')
        .replaceAll('"Projector"', '"Network Switch 12 in the corner rack"');
    return http.Response(body, response.statusCode);
  });
}

Future<void> _open(WidgetTester tester, Widget screen, {AuthProvider? auth}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0; // 360 x 800, a common phone size
  addTearDown(tester.view.reset);
  ApiService.client = _longDataClient();

  await tester.pumpWidget(createTestApp(screen, authProv: auth));
  await tester.runAsync(() async {
    await Future.delayed(const Duration(milliseconds: 200));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  setUp(() {
    StorageService.useInMemoryForTesting = true;
    StorageService.clearAll();
  });

  const roles = ['student', 'faculty', 'maintenance_staff', 'authority', 'admin'];

  for (final role in roles) {
    testWidgets('home fits a phone screen as $role', (tester) async {
      await _open(tester, const HomeScreen(), auth: _user(role));
      expect(tester.takeException(), isNull);
    });

    testWidgets('complaint detail fits a phone screen as $role', (tester) async {
      await _open(tester, const ComplaintDetailScreen(complaintId: 1), auth: _user(role));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('new complaint form fits with a long room name selected', (tester) async {
    await _open(tester, const CreateComplaintScreen(), auth: _user('student'));
    expect(tester.takeException(), isNull);
    expect(find.text('Classroom Building Floor 0 Staircase'), findsWidgets);
  });

  testWidgets('room field grows so a long name is not clipped', (tester) async {
    // A fixed one-line field clipped this to "Classroom Building Floor", with no way to tell
    // the staircase from the washroom. Large text, as two lines of the small test font still
    // fit inside the field's minimum height.
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, const CreateComplaintScreen(), auth: _user('student'));
    tester.takeException(); // Only the field's height matters at this size

    final roomField = find.byType(DropdownButtonFormField<Room>);
    final floorField = find.byType(DropdownButtonFormField<Floor>);
    expect(tester.getSize(roomField).height, greaterThan(tester.getSize(floorField).height));
  });

  testWidgets('login fits a phone screen', (tester) async {
    await _open(tester, const LoginScreen());
    expect(tester.takeException(), isNull);
  });

  testWidgets('register fits a phone screen', (tester) async {
    await _open(tester, const RegisterScreen());
    expect(tester.takeException(), isNull);
  });

  testWidgets('notifications fit a phone screen', (tester) async {
    await _open(tester, const NotificationsScreen());
    expect(tester.takeException(), isNull);
  });

  testWidgets('analytics fits a phone screen', (tester) async {
    await _open(tester, const AnalyticsDashboardScreen(), auth: _user('authority'));
    expect(tester.takeException(), isNull);
    // The ListView only builds cards on screen, so scroll down to lay out the bottom cards too.
    // The Recurring Faults title overflowed on a real phone before it could wrap.
    await tester.scrollUntilVisible(
      find.textContaining('Recurring Faults'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.textContaining('Recurring Faults'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin management fits a phone screen', (tester) async {
    await _open(tester, const AdminManagementScreen(), auth: _user('admin'));
    expect(tester.takeException(), isNull);
  });
}
