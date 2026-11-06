import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController(text: 'rahul.k@rvce.edu.in');
  final _passwordController = TextEditingController(text: 'password123');
  bool _obscurePassword = true;

  final List<Map<String, String>> _demoAccounts = [
    {
      'role': 'Student',
      'email': 'rahul.k@rvce.edu.in',
      'pass': 'password123',
      'desc': 'Rahul K (1RV21CS001)',
      'color': '4CAF50',
    },
    {
      'role': 'Staff',
      'email': 'ramesh.m@rvce.edu.in',
      'pass': 'password123',
      'desc': 'Ramesh M (Electrician)',
      'color': 'FF9800',
    },
    {
      'role': 'Faculty',
      'email': 'priya.sharma@rvce.edu.in',
      'pass': 'password123',
      'desc': 'Prof. Priya Sharma',
      'color': '2196F3',
    },
    {
      'role': 'Authority (HOD)',
      'email': 'hod.cse@rvce.edu.in',
      'pass': 'password123',
      'desc': 'HOD CSE (Escalations)',
      'color': '9C27B0',
    },
    {
      'role': 'Admin',
      'email': 'admin@rvce.edu.in',
      'pass': 'password123',
      'desc': 'System Administrator',
      'color': 'E91E63',
    },
  ];

  void _selectDemoAccount(Map<String, String> acc) {
    setState(() {
      _emailController.text = acc['email']!;
      _passwordController.text = acc['pass']!;
    });
  }

  void _showApiSettingsDialog() {
    final controller = TextEditingController(text: ApiConfig.baseUrl);
    String? testResult;
    bool testPassed = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('API Base URL Configuration'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Physical phone: enter the laptop's Wi-Fi IP, for example 192.168.1.5:8000. "
                'The phone and laptop must be on the same Wi-Fi. '
                'Emulator: 10.0.2.2:8000. Browser: localhost:8000.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  border: OutlineInputBorder(),
                ),
              ),
              if (testResult != null) ...[
                const SizedBox(height: 10),
                Text(
                  testResult!,
                  style: TextStyle(fontSize: 12, color: testPassed ? Colors.green.shade800 : Colors.red.shade700),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                final url = ApiConfig.normalize(controller.text) ?? ApiConfig.baseUrl;
                setDialogState(() => testResult = 'Testing $url ...');
                final problem = await ApiService.testConnection(url);
                setDialogState(() {
                  testPassed = problem == null;
                  testResult = problem ?? 'Connected to $url';
                });
              },
              child: const Text('Test'),
            ),
            ElevatedButton(
              onPressed: () async {
                await ApiConfig.saveCustomBaseUrl(controller.text);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!mounted) return;
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('API URL set to: ${ApiConfig.baseUrl}')),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleLogin() async {
    final email = _emailController.text.trim();
    final pass = _passwordController.text;

    if (email.isEmpty || pass.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter email and password')),
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final success = await auth.login(email, pass);
    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'Login failed'),
          backgroundColor: Colors.red.shade700,
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text('RVCE Campus Complaints'),
        backgroundColor: Colors.transparent,
        // The app bar theme uses white text, which disappears on this light page
        foregroundColor: const Color(0xFF1E3A8A),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Configure API URL',
            onPressed: _showApiSettingsDialog,
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              elevation: 4,
              shadowColor: Colors.black12,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              child: Padding(
                padding: const EdgeInsets.all(28.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Icon & Title
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.school_rounded,
                            size: 36,
                            color: Theme.of(context).primaryColor,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Smart Campus',
                                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                'Resource & Complaint Portal',
                                style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Demo account fast selector (visible only in debug mode)
                    if (kDebugMode) ...[
                      Text(
                        'QUICK DEMO ROLES (CLICK TO AUTOFILL)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _demoAccounts.map((acc) {
                          final isSelected = _emailController.text == acc['email'];
                          final color = Color(int.parse('FF${acc['color']}', radix: 16));
                          return ActionChip(
                            avatar: CircleAvatar(
                              backgroundColor: color,
                              radius: 7,
                            ),
                            label: Text(acc['role']!),
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? color : Colors.black87,
                            ),
                            backgroundColor: isSelected ? color.withValues(alpha: 0.15) : Colors.grey.shade100,
                            side: BorderSide(
                              color: isSelected ? color : Colors.grey.shade300,
                            ),
                            onPressed: () => _selectDemoAccount(acc),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Inputs
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: const Icon(Icons.email_outlined),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      ),
                      onSubmitted: (_) => _handleLogin(),
                    ),
                    const SizedBox(height: 20),

                    // Login Button
                    ElevatedButton(
                      onPressed: auth.isLoading ? null : _handleLogin,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 2,
                      ),
                      child: auth.isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text(
                              'Sign In',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                    ),
                    const SizedBox(height: 12),

                    // Register Link
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text("Don't have an account? ", style: TextStyle(fontSize: 13, color: Colors.grey)),
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const RegisterScreen()),
                            );
                          },
                          child: const Text('Register', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Connected Backend info
                    Center(
                      child: Text(
                        'Target API: ${ApiConfig.baseUrl}',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

