import 'package:flutter/material.dart';
import '../core/app_constants.dart';
import '../models/portal_bundle.dart';
import '../services/django_api_service.dart';
import 'home_screen.dart';
import 'grades_screen.dart';
import 'portal_sub_screens.dart';
import 'qr_scanner_screen.dart';
import 'student_academic_inbox_screen.dart';

class DashboardScreen extends StatefulWidget {
  final Map<String, dynamic> initialStudent;
  final VoidCallback onLogout;

  const DashboardScreen({
    super.key,
    required this.initialStudent,
    required this.onLogout,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _api = DjangoApiService();
  int selected = 0;
  PortalBundle? bundle;
  bool loading = true;
  String? error;

  final titles = const [
    'الرئيسية',
    'المحصلة الدراسية',
    'استعلام النتائج',
    'الرسوم الدراسية',
    'الحضور والغياب',
    'الملف الشخصي',
    'الاختبارات والرسائل',
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final fetched = await _api.fetchBundle();
      if (!mounted) return;
      setState(() {
        bundle = fetched;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (_api.token == null) {
        widget.onLogout();
        return;
      }
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openQrScanner() async {
    final registered = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (registered == true) await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final currentBundle = bundle ??
        PortalBundle(
          student: widget.initialStudent,
          overview: {},
          grades: [],
          fees: [],
          payments: [],
          attendance: [],
          notifications: [],
        );

    final pages = [
      HomeScreen(
        bundle: currentBundle,
        onNavigate: (i) => setState(() => selected = i),
        onRefresh: _loadData,
        onScan: _openQrScanner,
      ),
      GradesScreen(api: _api, onRefresh: _loadData),
      SemesterResultScreen(api: _api, onRefresh: _loadData),
      FeesScreen(
        fees: currentBundle.fees,
        payments: currentBundle.payments,
        onRefresh: _loadData,
      ),
      AttendanceScreen(
          attendance: currentBundle.attendance, onRefresh: _loadData),
      ProfileScreen(bundle: currentBundle),
      StudentAcademicInboxScreen(api: _api),
    ];

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      return Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              const Icon(Icons.school_rounded, color: kPurple),
              const SizedBox(width: 10),
              const Text('بوابة الطالب',
                  style: TextStyle(fontWeight: FontWeight.bold, color: kDark)),
              const Spacer(),
              IconButton(
                tooltip: 'تحديث البيانات',
                onPressed: _loadData,
                icon: const Icon(Icons.refresh_rounded),
              ),
              IconButton(
                tooltip: 'مسح رمز الحضور',
                onPressed: _openQrScanner,
                icon: const Icon(Icons.qr_code_scanner),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => selected = 5),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircleAvatar(
                        radius: 16,
                        backgroundColor: Color(0xFFEDE7F6),
                        child: Icon(Icons.person, size: 18, color: kPurple),
                      ),
                      const SizedBox(width: 8),
                      Text(currentBundle.student['full_name'] ?? '',
                          style: const TextStyle(fontSize: 13, color: kDark)),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'تسجيل الخروج',
                onPressed: widget.onLogout,
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
          ),
        ),
        body: loading && bundle == null
            ? const Center(child: CircularProgressIndicator())
            : Row(
                children: [
                  if (wide)
                    NavigationRail(
                      selectedIndex: selected,
                      onDestinationSelected: (i) =>
                          setState(() => selected = i),
                      labelType: NavigationRailLabelType.all,
                      backgroundColor: Colors.white,
                      destinations: const [
                        NavigationRailDestination(
                            icon: Icon(Icons.dashboard_outlined),
                            selectedIcon: Icon(Icons.dashboard),
                            label: Text('الرئيسية')),
                        NavigationRailDestination(
                            icon: Icon(Icons.grade_outlined),
                            selectedIcon: Icon(Icons.grade),
                            label: Text('المحصلة')),
                        NavigationRailDestination(
                            icon: Icon(Icons.query_stats),
                            selectedIcon: Icon(Icons.query_stats),
                            label: Text('النتائج')),
                        NavigationRailDestination(
                            icon: Icon(Icons.payments_outlined),
                            selectedIcon: Icon(Icons.payments),
                            label: Text('الرسوم')),
                        NavigationRailDestination(
                            icon: Icon(Icons.fact_check_outlined),
                            selectedIcon: Icon(Icons.fact_check),
                            label: Text('الحضور')),
                        NavigationRailDestination(
                            icon: Icon(Icons.person_outline),
                            selectedIcon: Icon(Icons.person),
                            label: Text('ملفي')),
                        NavigationRailDestination(
                            icon: Icon(Icons.quiz_outlined),
                            selectedIcon: Icon(Icons.quiz),
                            label: Text('الاختبارات والرسائل')),
                      ],
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        if (error != null)
                          Container(
                            width: double.infinity,
                            color: Colors.amber.shade100,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            child: Text('تنبيه اتصال: $error',
                                style: const TextStyle(fontSize: 12)),
                          ),
                        if (!wide)
                          Container(
                            color: Colors.white,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: List.generate(
                                  titles.length,
                                  (i) => Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4),
                                    child: ChoiceChip(
                                      label: Text(titles[i]),
                                      selected: selected == i,
                                      onSelected: (_) =>
                                          setState(() => selected = i),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Expanded(child: pages[selected]),
                      ],
                    ),
                  ),
                ],
              ),
      );
    });
  }
}
