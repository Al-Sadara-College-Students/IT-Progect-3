import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'core/app_constants.dart';
import 'services/django_api_service.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/teacher_dashboard_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox(kBoxName);
  runApp(const StudentPortalApp());
}

class StudentPortalApp extends StatelessWidget {
  const StudentPortalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'بوابة الطالب الجامعية',
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Arial',
        scaffoldBackgroundColor: kBg,
        colorScheme: ColorScheme.fromSeed(seedColor: kPurple),
        appBarTheme: const AppBarTheme(backgroundColor: kBg, elevation: 0),
      ),
      home: const Directionality(textDirection: TextDirection.rtl, child: AuthGate()),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _api = DjangoApiService();
  Map<String, dynamic>? user;
  String role = 'student';

  @override
  void initState() {
    super.initState();
    final box = Hive.box(kBoxName);
    final token = box.get('jwt_token');
    final cachedRole = box.get('user_role')?.toString();
    final cachedUser = box.get('cached_user');
    if (token != null && cachedUser is Map) {
      user = Map<String, dynamic>.from(cachedUser);
      role = cachedRole == 'teacher' ? 'teacher' : 'student';
    }
  }

  void _onLogin(Map<String, dynamic> loginData) {
    setState(() {
      role = loginData['role']?.toString() ?? 'student';
      user = Map<String, dynamic>.from(loginData[role] ?? {});
    });
  }

  Future<void> _onLogout() async {
    await _api.logout();
    if (!mounted) return;
    setState(() {
      user = null;
      role = 'student';
    });
  }

  @override
  Widget build(BuildContext context) {
    return user == null
        ? LoginScreen(onLogin: _onLogin)
        : role == 'teacher'
            ? TeacherDashboardScreen(initialTeacher: user!, onLogout: _onLogout)
            : DashboardScreen(initialStudent: user!, onLogout: _onLogout);
  }
}
