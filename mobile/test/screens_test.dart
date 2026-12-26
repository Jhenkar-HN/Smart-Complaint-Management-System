import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:mobile/models/user.dart';
import 'package:mobile/providers/auth_provider.dart';
import 'package:mobile/providers/complaints_provider.dart';
import 'package:mobile/services/api_service.dart';
import 'package:mobile/services/photo_service.dart';
import 'package:mobile/services/storage_service.dart';
import 'package:mobile/screens/login_screen.dart';
import 'package:mobile/screens/home_screen.dart';
import 'package:mobile/screens/create_complaint_screen.dart';
import 'package:mobile/screens/complaint_detail_screen.dart';
import 'package:mobile/screens/analytics_dashboard_screen.dart';
import 'package:mobile/screens/register_screen.dart';
import 'package:mobile/screens/notifications_screen.dart';
import 'package:mobile/screens/admin_management_screen.dart';

class _FakePicker extends ImagePicker {
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    // A valid 1x1 PNG
    final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
    return XFile.fromData(png, name: 'done.png');
  }
}

MockClient createTestMockClient() {
  return MockClient((request) async {
    final path = request.url.path;

    if (path.contains('/campus/buildings') && !path.contains('/floors')) {
      return http.Response(
        jsonEncode([
          {'building_id': 1, 'name': 'Classroom Building', 'total_floors': 4, 'has_lift': true}
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/floors') && !path.contains('/rooms')) {
      return http.Response(
        jsonEncode([
          {'floor_id': 1, 'building_id': 1, 'floor_no': 1}
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/rooms') && !path.contains('/assets')) {
      return http.Response(
        jsonEncode([
          {
            'room_id': 1,
            'floor_id': 1,
            'room_no': '101',
            'name': 'Classroom 101',
            'type': 'classroom',
            'capacity': 60,
            'incharge_id': null
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/assets')) {
      return http.Response(
        jsonEncode([
          {
            'asset_id': 1,
            'room_id': 1,
            'name': 'Projector',
            'category': 'electrical',
            'installation_date': null,
            'working_status': 'working'
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path == '/nlp/suggest') {
      return http.Response(jsonEncode({
        'predicted_category': 'equipment',
        'confidence': request.body.contains('blurry') ? 0.85 : 0.38,
        'suggested_priority': 'medium',
      }), 200);
    }

    if (path == '/complaints/' || path == '/complaints') {
      return http.Response(
        jsonEncode([
          {
            'complaint_id': 1,
            'room_id': 1,
            'room_name': 'Classroom 101',
            'room_no': '101',
            'building_name': 'Classroom Building',
            'asset_name': 'Projector',
            'category_name': 'electrical',
            'description': 'Projector lamp flickering',
            'priority': 'high',
            'status': 'registered',
            'escalation_level': 0,
            'reporter_id': 33,
            'reporter_name': 'Rahul Krishnan',
            'created_at': '2026-11-04T10:00:00Z',
            'updated_at': '2026-11-04T10:00:00Z'
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/complaints/1')) {
      return http.Response(
        jsonEncode({
          'complaint': {
            'complaint_id': 1,
            'room_id': 1,
            'room_name': 'Classroom 101',
            'room_no': '101',
            'building_name': 'Classroom Building',
            'asset_name': 'Projector',
            'category_name': 'electrical',
            'description': 'Projector lamp flickering',
            'priority': 'high',
            'status': 'registered',
            'escalation_level': 0,
            'reporter_id': 33,
            'reporter_name': 'Rahul Krishnan',
            'created_at': '2026-11-04T10:00:00Z',
            'updated_at': '2026-11-04T10:00:00Z'
          },
          'status_history': [
            {
              'history_id': 1,
              'old_status': null,
              'new_status': 'registered',
              'changed_by': 33,
              'changed_by_name': 'Rahul Krishnan',
              'changed_at': '2026-11-04T10:00:00Z',
              'remarks': 'Complaint filed'
            }
          ],
          'photos': []
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/analytics/stats')) {
      return http.Response(
        jsonEncode({
          'total': 50,
          'registered': 10,
          'assigned': 15,
          'in_progress': 10,
          'resolved': 10,
          'closed': 5,
          'reopened': 0,
          'escalated': 2
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/analytics/buildings')) {
      return http.Response(
        jsonEncode([
          {
            'building_id': 1,
            'building_name': 'Classroom Building',
            'total_complaints': 25,
            'open_complaints': 10,
            'avg_resolution_hours': 12.5
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/analytics/staff-workload')) {
      return http.Response(
        jsonEncode([
          {
            'staff_id': 24,
            'staff_name': 'Ramesh Electrician',
            'active_complaints': 4,
            'total_resolved': 20,
            'avg_rating': 4.8
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/analytics/recurring-faults')) {
      return http.Response(
        jsonEncode([
          {
            'asset_id': 1,
            'asset_name': 'Projector',
            'building_name': 'Classroom Building',
            'room_name': 'Classroom 101',
            'complaint_count': 4
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/auth/register')) {
      return http.Response(
        jsonEncode({'user_id': 99, 'message': 'Registered successfully'}),
        201,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/notifications') && !path.contains('/read')) {
      return http.Response(
        jsonEncode([
          {
            'notification_id': 'notif_1',
            'recipient_id': 33,
            'recipient_role': 'student',
            'complaint_id': 1,
            'message': 'Your complaint #1 was assigned to Ramesh Electrician',
            'event_type': 'assignment',
            'read': false,
            'created_at': '2026-11-04T10:30:00Z'
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/notifications/') && path.contains('/read')) {
      return http.Response(
        jsonEncode({'success': true}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/admin/users') && !path.contains('/status')) {
      return http.Response(
        jsonEncode([
          {
            'user_id': 33,
            'name': 'Rahul Krishnan',
            'email': 'rahul.k@rvce.edu.in',
            'identifier': '1RV21CS001',
            'role': 'student',
            'status': 'active'
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/admin/users/') && path.contains('/status')) {
      return http.Response(
        jsonEncode({'user_id': 33, 'status': 'inactive'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/admin/rooms')) {
      return http.Response(
        jsonEncode([
          {
            'room_id': 1,
            'floor_id': 1,
            'room_no': '101',
            'name': 'Classroom 101',
            'type': 'classroom',
            'capacity': 60,
            'building_name': 'Classroom Building',
            'floor_no': 1,
            'incharge_name': 'Dr. Rajesh Kumar'
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/admin/assets') && !path.contains('/status')) {
      return http.Response(
        jsonEncode([
          {
            'asset_id': 1,
            'room_id': 1,
            'name': 'Projector',
            'category': 'electrical',
            'working_status': 'working',
            'room_no': '101',
            'room_name': 'Classroom 101',
            'building_name': 'Classroom Building'
          }
        ]),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/admin/assets/') && path.contains('/status')) {
      return http.Response(
        jsonEncode({'asset_id': 1, 'working_status': 'under_repair'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/complaints/1/priority')) {
      return http.Response(
        jsonEncode({'complaint_id': 1, 'priority': 'high'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    if (path.contains('/complaints/1/assign')) {
      return http.Response(
        jsonEncode({'success': true, 'message': 'Complaint assigned'}),
        200,
        headers: {'content-type': 'application/json'},
      );
    }

    return http.Response(jsonEncode({}), 200, headers: {'content-type': 'application/json'});
  });
}

Widget createTestApp(Widget child, {AuthProvider? authProv, ComplaintsProvider? compProv}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => authProv ?? AuthProvider()),
      ChangeNotifierProvider<ComplaintsProvider>(create: (_) => compProv ?? ComplaintsProvider()),
    ],
    child: MaterialApp(
      home: child,
    ),
  );
}

void main() {
  setUp(() {
    StorageService.useInMemoryForTesting = true;
    StorageService.clearAll();
    ApiService.client = createTestMockClient();
  });

  group('LoginScreen Widget Tests', () {
    testWidgets('renders portal title, quick demo role chips, and inputs', (WidgetTester tester) async {
      final authProv = AuthProvider();
      await tester.runAsync(() async {
        await authProv.checkAuth();
      });

      await tester.pumpWidget(createTestApp(const LoginScreen(), authProv: authProv));
      await tester.pump();

      expect(find.text('Smart Campus'), findsOneWidget);
      expect(find.text('Resource & Complaint Portal'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);

      // Verify Demo chips
      expect(find.text('Student'), findsOneWidget);
      expect(find.text('Staff'), findsOneWidget);
      expect(find.text('Faculty'), findsOneWidget);
      expect(find.text('Authority (HOD)'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);

      // Tap 'Staff' chip and verify email field changes
      await tester.tap(find.text('Staff'));
      await tester.pump();

      expect(find.text('ramesh.m@rvce.edu.in'), findsOneWidget);

      // Tap 'Authority (HOD)' chip
      await tester.tap(find.text('Authority (HOD)'));
      await tester.pump();

      expect(find.text('hod.cse@rvce.edu.in'), findsOneWidget);

      // Tap API settings button
      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump();

      expect(find.text('API Base URL Configuration'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });
  });

  group('HomeScreen Widget Tests', () {
    testWidgets('renders filter chips and FloatingActionButton for student', (WidgetTester tester) async {
      final authProv = AuthProvider();
      authProv.setUserForTesting(AppUser(
        userId: 33,
        name: 'Rahul Krishnan',
        email: 'rahul.k@rvce.edu.in',
        identifier: '1RV21CS001',
        role: 'student',
        status: 'active',
      ));

      await tester.pumpWidget(createTestApp(const HomeScreen(), authProv: authProv));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Smart Campus Portal'), findsOneWidget);
      expect(find.text('Rahul Krishnan (STUDENT)'), findsOneWidget);
      expect(find.text('My Registered Complaints'), findsOneWidget);

      // Filter chips
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Registered'), findsOneWidget);
      expect(find.text('In_progress'), findsOneWidget);
      expect(find.text('Resolved'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);

      // Verify FloatingActionButton is shown for student
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.text('New Complaint'), findsOneWidget);
    });
  });

  group('CreateComplaintScreen Widget Tests', () {
    testWidgets('uncertain category needs confirmation or a manual selection', (tester) async {
      await tester.pumpWidget(createTestApp(const CreateComplaintScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Projector is dim');
      await tester.tap(find.text('AI Detect'));
      await tester.pumpAndSettle();
      final field = find.byType(DropdownButtonFormField<String>).first;
      expect(tester.state<FormFieldState<String>>(field).validate(), isFalse);
      await tester.pump();
      await tester.ensureVisible(find.text('Confirm equipment'));
      await tester.tap(find.text('Confirm equipment'));
      await tester.pumpAndSettle();
      expect(tester.state<FormFieldState<String>>(field).value, 'equipment');
      expect(tester.state<FormFieldState<String>>(field).validate(), isTrue);
      expect(find.text('Confirm equipment'), findsNothing);
    });

    testWidgets('a confident suggestion applies and can be overridden', (tester) async {
      await tester.pumpWidget(createTestApp(const CreateComplaintScreen()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Projector is blurry');
      await tester.tap(find.text('AI Detect'));
      await tester.pumpAndSettle();
      expect(find.text('Selected category: equipment'), findsOneWidget);
      expect(find.text('Confirm equipment'), findsNothing);
      final field = find.byType(DropdownButtonFormField<String>).first;
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Network').last);
      await tester.pumpAndSettle();
      expect(find.text('Selected category: network'), findsOneWidget);
    });

    testWidgets('renders complaint submission form fields and NLP action', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(const CreateComplaintScreen()));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Register New Complaint'), findsOneWidget);
      expect(find.text('AI Detect'), findsOneWidget);
      expect(find.text('Attach Photo (Optional)'), findsOneWidget);
      expect(find.text('From Gallery'), findsOneWidget);
      expect(find.text('Take Photo'), findsOneWidget);
      expect(find.text('Submit Complaint'), findsOneWidget);
    });
  });

  group('ComplaintDetailScreen Widget Tests', () {
    testWidgets('renders detail sections with audit trail and role-gated buttons', (WidgetTester tester) async {
      final authProv = AuthProvider();
      authProv.setUserForTesting(AppUser(
        userId: 23,
        name: 'Dr. Rajesh Kumar',
        email: 'hod.cse@rvce.edu.in',
        identifier: 'EMP001',
        role: 'authority',
        status: 'active',
      ));

      await tester.pumpWidget(createTestApp(
        const ComplaintDetailScreen(complaintId: 1),
        authProv: authProv,
      ));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Complaint #1'), findsOneWidget);
      expect(find.text('Lifecycle Audit Trail'), findsOneWidget);
      expect(find.text('Attached Photos'), findsOneWidget);
      expect(find.text('Assign Staff'), findsOneWidget);
    });

    testWidgets('status dialog keeps its controls after a completion photo is attached', (WidgetTester tester) async {
      // On a real device the whole dialog went blank at this point, leaving staff stuck
      // Wide, as the test font is much wider than a real one and would overflow other rows
      tester.view.physicalSize = const Size(2400, 3000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final original = ApiService.client;
      ApiService.client = MockClient((request) async {
        final response = await original.send(http.Request(request.method, request.url));
        final body = await response.stream.bytesToString();
        return http.Response(body.replaceAll('"registered"', '"assigned"'), response.statusCode);
      });
      complaintPhotoPicker = _FakePicker();
      addTearDown(() {
        ApiService.client = original;
        complaintPhotoPicker = ImagePicker();
      });

      final authProv = AuthProvider();
      authProv.setUserForTesting(AppUser(
        userId: 3,
        name: 'Ramesh Electrician',
        email: 'ramesh.m@rvce.edu.in',
        identifier: 'EMP-M-001',
        role: 'maintenance_staff',
        status: 'active',
      ));

      await tester.pumpWidget(createTestApp(
        const ComplaintDetailScreen(complaintId: 1),
        authProv: authProv,
      ));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Update Status & Completion Photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Attach Completion Photo'));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(find.text('Update Work Status'), findsOneWidget);
      expect(find.byType(Image), findsWidgets);
      final update = find.widgetWithText(ElevatedButton, 'Update');
      expect(update, findsOneWidget);
      expect(tester.getSize(update).width, greaterThan(0));
    });
  });

  group('AnalyticsDashboardScreen Widget Tests', () {
    testWidgets('renders analytics layout with KPI cards and views', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(const AnalyticsDashboardScreen()));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Campus Analytics & Reports'), findsOneWidget);
      expect(find.text('Total Filed'), findsOneWidget);
      expect(find.text('Resolved'), findsNWidgets(2)); // Card + chart legend
      expect(find.text('Closed'), findsNWidgets(2)); // Card + chart legend
      expect(find.text('Escalated'), findsOneWidget);
      expect(find.text('Status Distribution'), findsOneWidget);
      expect(find.text('Complaints by Building (MySQL View)'), findsOneWidget);
    });
  });

  group('RegisterScreen Widget Tests', () {
    testWidgets('renders registration form fields and student/faculty role toggle', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(const RegisterScreen()));
      await tester.pump();

      expect(find.text('Create Account'), findsNWidgets(2));
      expect(find.text('Campus Member Registration'), findsOneWidget);
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('USN (e.g. 1RV21CS001)'), findsOneWidget);
      expect(find.text('Student'), findsOneWidget);
      expect(find.text('Faculty'), findsOneWidget);

      // Tap Faculty chip
      await tester.tap(find.text('Faculty'));
      await tester.pump();
      expect(find.text('Employee ID (e.g. EMP-F-001)'), findsOneWidget);
    });
  });

  group('NotificationsScreen Widget Tests', () {
    testWidgets('renders notifications list with items and read state', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(const NotificationsScreen()));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Notifications'), findsOneWidget);
      expect(find.textContaining('Your complaint #1 was assigned'), findsOneWidget);
    });
  });

  group('AdminManagementScreen Widget Tests', () {
    testWidgets('renders 3 admin tabs and displays users, rooms, assets', (WidgetTester tester) async {
      await tester.pumpWidget(createTestApp(const AdminManagementScreen()));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Admin Management'), findsOneWidget);
      expect(find.text('Users'), findsOneWidget);
      expect(find.text('Rooms'), findsOneWidget);
      expect(find.text('Assets'), findsOneWidget);

      // Verify user loaded
      expect(find.text('Rahul Krishnan'), findsOneWidget);
      expect(find.textContaining('1RV21CS001'), findsOneWidget);

      // Switch to Rooms tab
      await tester.tap(find.text('Rooms'));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Classroom 101'), findsOneWidget);
      expect(find.text('Add Room'), findsOneWidget);

      // Switch to Assets tab
      await tester.tap(find.text('Assets'));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Projector'), findsOneWidget);
      expect(find.text('Add Asset'), findsOneWidget);
    });
  });

  group('HomeScreen Scope Tabs & Actions Widget Tests', () {
    testWidgets('renders My Lab/Room tab for faculty', (WidgetTester tester) async {
      final authProv = AuthProvider();
      authProv.setUserForTesting(AppUser(
        userId: 21,
        name: 'Prof. Rao',
        email: 'prof.rao@rvce.edu.in',
        identifier: 'FAC001',
        role: 'faculty',
        status: 'active',
      ));

      await tester.pumpWidget(createTestApp(const HomeScreen(), authProv: authProv));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('My Lab/Room'), findsOneWidget);
      expect(find.text('All Complaints'), findsOneWidget);
    });

    testWidgets('renders Escalated tab and Admin Management icon for admin', (WidgetTester tester) async {
      final authProv = AuthProvider();
      authProv.setUserForTesting(AppUser(
        userId: 1,
        name: 'System Admin',
        email: 'admin@rvce.edu.in',
        identifier: 'ADM001',
        role: 'admin',
        status: 'active',
      ));

      await tester.pumpWidget(createTestApp(const HomeScreen(), authProv: authProv));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Escalated'), findsOneWidget);
      expect(find.byIcon(Icons.admin_panel_settings_outlined), findsOneWidget);
      expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
    });
  });

  group('ComplaintDetailScreen Priority & Assign Widget Tests', () {
    testWidgets('renders Priority button and opens dialog for authority', (WidgetTester tester) async {
      final authProv = AuthProvider();
      authProv.setUserForTesting(AppUser(
        userId: 23,
        name: 'Dr. Rajesh Kumar',
        email: 'hod.cse@rvce.edu.in',
        identifier: 'EMP001',
        role: 'authority',
        status: 'active',
      ));

      await tester.pumpWidget(createTestApp(
        const ComplaintDetailScreen(complaintId: 1),
        authProv: authProv,
      ));
      await tester.runAsync(() async {
        await Future.delayed(const Duration(milliseconds: 200));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Priority'), findsOneWidget);
      await tester.tap(find.text('Priority'));
      await tester.pump();

      expect(find.text('Change Priority'), findsOneWidget);
      expect(find.text('Low'), findsOneWidget);
      expect(find.text('Medium'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
    });
  });
}
