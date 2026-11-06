import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'config.dart';
import 'providers/auth_provider.dart';
import 'providers/complaints_provider.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/push_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiConfig.load(); // The saved server URL must be known before the first API call
  PushService.init(); // Not awaited: the app must start even if Firebase is missing or slow
  runApp(const CampusComplaintApp());
}

class CampusComplaintApp extends StatelessWidget {
  const CampusComplaintApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ComplaintsProvider()),
      ],
      child: MaterialApp(
        title: 'Smart Campus Resource & Complaints',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: PushService.messengerKey,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF1A365D), // Deep campus navy
            primary: const Color(0xFF1E3A8A),
            secondary: const Color(0xFF0D9488),
          ),
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFF1E3A8A),
            foregroundColor: Colors.white,
            elevation: 1,
            centerTitle: false,
          ),
          cardTheme: CardThemeData(
            elevation: 1.5,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          floatingActionButtonTheme: const FloatingActionButtonThemeData(
            backgroundColor: Color(0xFF1E3A8A),
            foregroundColor: Colors.white,
          ),
        ),
        home: const AuthGate(),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    // Only the startup check replaces the screen. During a login attempt the LoginScreen must
    // stay mounted, otherwise its error message and typed values are lost when login fails.
    if (auth.isInitializing) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text(
                'Connecting to Campus System...',
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }

    if (auth.isAuthenticated) {
      return const HomeScreen();
    }

    return const LoginScreen();
  }
}
