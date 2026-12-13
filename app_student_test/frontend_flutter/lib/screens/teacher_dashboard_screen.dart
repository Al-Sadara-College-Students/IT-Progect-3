import 'dart:async';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../core/app_constants.dart';
import '../core/platform_helper.dart';
import '../services/django_api_service.dart';
import 'teacher_announcements_screen.dart';
import 'teacher_curriculum_screen.dart';
import 'teacher_lectures_screen.dart';
import 'teacher_mock_exam_screen.dart';

class TeacherDashboardScreen extends StatefulWidget {
  final Map<String, dynamic> initialTeacher;
  final VoidCallback onLogout;
  const TeacherDashboardScreen(
      {super.key, required this.initialTeacher, required this.onLogout});

  @override
  State<TeacherDashboardScreen> createState() => _TeacherDashboardScreenState();
}

class _TeacherDashboardScreenState extends State<TeacherDashboardScreen> {
  final _api = DjangoApiService();
  int selected = 0;
  bool loading = true;
  Map<String, dynamic> bundle = {};
  String? error;
  int? _attendanceLectureId;
  Map<String, dynamic>? _progressLecture;

  List<Map<String, dynamic>> _list(String key) => (bundle[key] as List? ?? [])
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await _api.fetchTeacherBundle();
      if (!mounted) return;
      setState(() {
        bundle = data;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final lectures = _list('lectures');
    final teacher =
        Map<String, dynamic>.from(bundle['teacher'] ?? widget.initialTeacher);
    final pages = [
      _TeacherHome(
          bundle: bundle, onNavigate: (i) => setState(() => selected = i)),
      TeacherCurriculumScreen(
        api: _api,
        initialLecture: _progressLecture,
        onProgressUpdated: _load,
      ),
      _AttendancePage(
          api: _api,
          lectures: lectures,
          onRefresh: _load,
          initialLectureId: _attendanceLectureId),
      TeacherLecturesScreen(
          lectures: lectures,
          api: _api,
          onRefresh: _load,
          onPrepareAttendance: (lectureId) => setState(() {
                _attendanceLectureId = lectureId;
                selected = 2;
              }),
          onOpenProgress: (lecture) => setState(() {
                _progressLecture = lecture;
                selected = 1;
              })),
      TeacherMockExamScreen(api: _api),
      TeacherAnnouncementsScreen(api: _api),
      _TeacherProfile(teacher: teacher, onLogout: widget.onLogout),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('بوابة الأستاذ',
            style: TextStyle(fontWeight: FontWeight.bold, color: kDark)),
        actions: [
          IconButton(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث'),
          IconButton(
              onPressed: () => setState(() => selected = 6),
              icon: const Icon(Icons.person_outline),
              tooltip: 'الملف الشخصي'),
          IconButton(
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout_rounded),
              tooltip: 'خروج'),
        ],
      ),
      body: loading && bundle.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Row(children: [
              if (wide)
                NavigationRail(
                  selectedIndex: selected,
                  onDestinationSelected: (i) => setState(() => selected = i),
                  labelType: NavigationRailLabelType.all,
                  backgroundColor: Colors.white,
                  destinations: const [
                    NavigationRailDestination(
                        icon: Icon(Icons.dashboard_outlined),
                        selectedIcon: Icon(Icons.dashboard),
                        label: Text('الرئيسية')),
                    NavigationRailDestination(
                        icon: Icon(Icons.menu_book_outlined),
                        selectedIcon: Icon(Icons.menu_book),
                        label: Text('الخطة والتقدم')),
                    NavigationRailDestination(
                        icon: Icon(Icons.qr_code_2),
                        selectedIcon: Icon(Icons.qr_code_2),
                        label: Text('الحضور')),
                    NavigationRailDestination(
                        icon: Icon(Icons.school_outlined),
                        selectedIcon: Icon(Icons.school),
                        label: Text('المحاضرات')),
                    NavigationRailDestination(
                        icon: Icon(Icons.quiz_outlined),
                        selectedIcon: Icon(Icons.quiz),
                        label: Text('اختبار تجريبي')),
                    NavigationRailDestination(
                        icon: Icon(Icons.campaign_outlined),
                        selectedIcon: Icon(Icons.campaign),
                        label: Text('الرسائل')),
                    NavigationRailDestination(
                        icon: Icon(Icons.person_outline),
                        selectedIcon: Icon(Icons.person),
                        label: Text('ملفي')),
                  ],
                ),
              Expanded(
                  child: Column(children: [
                if (error != null)
                  Container(
                      width: double.infinity,
                      color: Colors.red.shade50,
                      padding: const EdgeInsets.all(10),
                      child: Text(error!)),
                if (!wide)
                  SizedBox(
                      height: 60,
                      child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          scrollDirection: Axis.horizontal,
                          children: [
                            ChoiceChip(
                                label: const Text('الرئيسية'),
                                selected: selected == 0,
                                onSelected: (_) =>
                                    setState(() => selected = 0)),
                            const SizedBox(width: 6),
                            ChoiceChip(
                                label: const Text('الخطة والتقدم'),
                                selected: selected == 1,
                                onSelected: (_) =>
                                    setState(() => selected = 1)),
                            const SizedBox(width: 6),
                            ChoiceChip(
                                label: const Text('الحضور'),
                                selected: selected == 2,
                                onSelected: (_) =>
                                    setState(() => selected = 2)),
                            const SizedBox(width: 6),
                            ChoiceChip(
                                label: const Text('المحاضرات'),
                                selected: selected == 3,
                                onSelected: (_) =>
                                    setState(() => selected = 3)),
                            const SizedBox(width: 6),
                            ChoiceChip(
                                label: const Text('اختبار تجريبي'),
                                selected: selected == 4,
                                onSelected: (_) =>
                                    setState(() => selected = 4)),
                            const SizedBox(width: 6),
                            ChoiceChip(
                                label: const Text('الرسائل'),
                                selected: selected == 5,
                                onSelected: (_) =>
                                    setState(() => selected = 5)),
                            const SizedBox(width: 6),
                            ChoiceChip(
                                label: const Text('ملفي'),
                                selected: selected == 6,
                                onSelected: (_) =>
                                    setState(() => selected = 6)),
                          ])),
                Expanded(
                    child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: KeyedSubtree(
                      key: ValueKey(selected), child: pages[selected]),
                )),
              ])),
            ]),
    );
  }
}

class _TeacherHome extends StatelessWidget {
  final Map<String, dynamic> bundle;
  final ValueChanged<int> onNavigate;
  const _TeacherHome({required this.bundle, required this.onNavigate});
  @override
  Widget build(BuildContext context) {
    final teacher = bundle['teacher'] ?? {};
    final overview = bundle['overview'] ?? {};
    return ListView(padding: const EdgeInsets.all(24), children: [
      Container(
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                  colors: [Color(0xFF49347D), Color(0xFF8065C9)])),
          child: Text(
              'مرحباً، ${teacher['full_name'] ?? 'الأستاذ'}\n${teacher['department'] ?? ''}',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold))),
      const SizedBox(height: 20),
      Wrap(spacing: 12, runSpacing: 12, children: [
        _Stat('محاضراتي', '${overview['lectures_count'] ?? 0}',
            Icons.calendar_month),
        _Stat('محاضرات اليوم', '${overview['today_lectures_count'] ?? 0}',
            Icons.today_outlined),
        _Stat(
            'الأقسام', '${overview['departments_count'] ?? 0}', Icons.category),
        _Stat('محاضرات دُرست', '${overview['lectures_taught_count'] ?? 0}',
            Icons.school),
        _Stat('طلبات معلقة', '${overview['pending_changes'] ?? 0}',
            Icons.pending_actions),
        _Stat('تسجيلات الحضور', '${overview['attendance_records_count'] ?? 0}',
            Icons.fact_check_outlined),
      ]),
      const SizedBox(height: 20),
      Wrap(spacing: 12, runSpacing: 12, children: [
        FilledButton.icon(
            onPressed: () => onNavigate(1),
            icon: const Icon(Icons.menu_book),
            label: const Text('الخطة والتقدم')),
        FilledButton.icon(
            onPressed: () => onNavigate(2),
            icon: const Icon(Icons.qr_code),
            label: const Text('إنشاء حضور')),
        OutlinedButton.icon(
            onPressed: () => onNavigate(3),
            icon: const Icon(Icons.school),
            label: const Text('محاضراتي')),
        OutlinedButton.icon(
            onPressed: () => onNavigate(4),
            icon: const Icon(Icons.quiz_outlined),
            label: const Text('رفع اختبار تجريبي')),
        OutlinedButton.icon(
            onPressed: () => onNavigate(5),
            icon: const Icon(Icons.campaign_outlined),
            label: const Text('رسالة عامة')),
      ]),
    ]);
  }
}

class _TeacherProfile extends StatelessWidget {
  final Map<String, dynamic> teacher;
  final VoidCallback onLogout;

  const _TeacherProfile({required this.teacher, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final fields = <(IconData, String, String)>[
      (
        Icons.badge_outlined,
        'الرقم الوظيفي',
        teacher['employee_number']?.toString() ?? ''
      ),
      (
        Icons.email_outlined,
        'البريد الإلكتروني',
        teacher['email']?.toString() ?? ''
      ),
      (
        Icons.account_balance_outlined,
        'الكلية',
        teacher['college']?.toString() ?? ''
      ),
      (
        Icons.category_outlined,
        'القسم',
        teacher['department']?.toString() ?? ''
      ),
      (Icons.phone_outlined, 'رقم الهاتف', teacher['phone']?.toString() ?? ''),
    ];
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text('الملف الشخصي والإعدادات',
            style: TextStyle(
                fontSize: 25, fontWeight: FontWeight.bold, color: kDark)),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 38,
                  backgroundColor: Color(0xFFEDE7F6),
                  child: Icon(Icons.person, color: kPurple, size: 42),
                ),
                const SizedBox(height: 12),
                Text(teacher['full_name']?.toString() ?? 'الأستاذ',
                    style: const TextStyle(
                        fontSize: 21, fontWeight: FontWeight.bold)),
                ...fields.map((field) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(field.$1, color: kPurple),
                      title: Text(field.$2),
                      subtitle: Text(field.$3.isEmpty ? 'غير متوفر' : field.$3),
                    )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: const ListTile(
            leading: Icon(Icons.settings_outlined, color: kPurple),
            title: Text('إعدادات الحساب'),
            subtitle: Text(
                'الدخول محمي برمز جلسة JWT؛ سجّل الخروج عند استخدام جهاز مشترك.'),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onLogout,
          icon: const Icon(Icons.logout),
          label: const Text('تسجيل الخروج'),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String title, value;
  final IconData icon;
  const _Stat(this.title, this.value, this.icon);
  @override
  Widget build(BuildContext context) => SizedBox(
      width: 210,
      child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            CircleAvatar(
                backgroundColor: const Color(0xFFEDE7F6),
                child: Icon(icon, color: kPurple)),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title, style: const TextStyle(color: Colors.black54)),
                  Text(value,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold))
                ]))
          ])));
}

class _AttendancePage extends StatefulWidget {
  final List<Map<String, dynamic>> lectures;
  final DjangoApiService api;
  final Future<void> Function() onRefresh;
  final int? initialLectureId;

  const _AttendancePage({
    required this.api,
    required this.lectures,
    required this.onRefresh,
    required this.initialLectureId,
  });

  @override
  State<_AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<_AttendancePage> {
  final List<int> _durations = const [60, 120, 300, 600];
  List<Map<String, dynamic>> _sessions = [];
  Map<String, dynamic>? _selectedSession;
  List<Map<String, dynamic>> _records = [];
  int? _selectedLectureId;
  int _validitySeconds = 120;
  String? _qrPayload;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  Timer? _timer;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialLectureId != null &&
        widget.lectures.any((lecture) =>
            int.tryParse(lecture['id'].toString()) ==
            widget.initialLectureId)) {
      _selectedLectureId = widget.initialLectureId;
    } else if (widget.lectures.isNotEmpty) {
      _selectedLectureId = int.tryParse(widget.lectures.first['id'].toString());
    }
    _loadSessions();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _ticks++;
      if (_selectedSession != null) setState(() {});
      if (_ticks % 5 == 0) _refreshLive();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadSessions() async {
    try {
      final sessions = await widget.api.fetchAttendanceSessions();
      if (!mounted) return;
      setState(() {
        _sessions = sessions;
        _loading = false;
        _error = null;
        if (_selectedSession == null) {
          final current = sessions.where((item) =>
              item['is_open'] == true &&
              (_selectedLectureId == null ||
                  int.tryParse(item['lecture_id'].toString()) ==
                      _selectedLectureId));
          if (current.isNotEmpty) {
            _selectedSession = current.first;
            _selectedLectureId =
                int.tryParse(_selectedSession!['lecture_id'].toString());
          }
        } else {
          final id = _selectedSession!['id'];
          final updated = sessions.where((item) => item['id'] == id);
          if (updated.isNotEmpty) _selectedSession = updated.first;
        }
      });
      if (_selectedSession != null) await _refreshLive();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _refreshLive() async {
    final id = int.tryParse(_selectedSession?['id']?.toString() ?? '');
    if (id == null) return;
    try {
      final detail = await widget.api.fetchAttendanceSession(id);
      if (!mounted || _selectedSession?['id'] != id) return;
      setState(() {
        _selectedSession = Map<String, dynamic>.from(detail['session']);
        _records = (detail['records'] as List? ?? [])
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        _sessions = _sessions
            .map((item) => item['id'] == id ? _selectedSession! : item)
            .toList();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _createSession() async {
    if (_selectedLectureId == null) return;
    await _runAction(() async {
      final result = await widget.api
          .createAttendanceSession(_selectedLectureId!, _validitySeconds);
      final session = Map<String, dynamic>.from(result['session']);
      setState(() {
        _selectedSession = session;
        _selectedLectureId = int.tryParse(session['lecture_id'].toString());
        _qrPayload = result['qr_payload']?.toString();
        _records = [];
      });
      await _loadSessions();
    });
  }

  Future<void> _renewSession() async {
    final id = int.tryParse(_selectedSession?['id']?.toString() ?? '');
    if (id == null) return;
    await _runAction(() async {
      final result =
          await widget.api.renewAttendanceSession(id, _validitySeconds);
      setState(() {
        _selectedSession = Map<String, dynamic>.from(result['session']);
        _qrPayload = result['qr_payload']?.toString();
      });
      await _refreshLive();
      await _loadSessions();
    });
  }

  Future<void> _closeSession() async {
    final id = int.tryParse(_selectedSession?['id']?.toString() ?? '');
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إغلاق جلسة الحضور؟'),
        content: const Text(
            'سيتم منع التسجيل وإضافة الغياب للطلاب المسجلين في المقرر.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('إغلاق الجلسة')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _runAction(() async {
      final result = await widget.api.closeAttendanceSession(id);
      setState(() {
        _selectedSession = Map<String, dynamic>.from(result['session']);
        _records = (result['records'] as List? ?? [])
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        _qrPayload = null;
      });
      await _loadSessions();
      await widget.onRefresh();
    });
  }

  Future<void> _selectSession(Map<String, dynamic> session) async {
    setState(() {
      _selectedSession = session;
      _selectedLectureId = int.tryParse(session['lecture_id'].toString());
      _qrPayload = null;
      _records = [];
    });
    await _refreshLive();
  }

  Future<void> _updateStatus(Map<String, dynamic> record, String status) async {
    final sessionId = int.tryParse(_selectedSession?['id']?.toString() ?? '');
    final recordId = int.tryParse(record['id']?.toString() ?? '');
    if (sessionId == null || recordId == null) return;
    await _runAction(() async {
      await widget.api.updateSessionAttendance(sessionId, recordId, status);
      await _refreshLive();
    });
  }

  Future<void> _exportCsv() async {
    await _runAction(() async {
      final bytes =
          await widget.api.exportAttendanceCsv(lectureId: _selectedLectureId);
      await saveAttendanceCsv(bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تصدير سجل الحضور بصيغة CSV')));
    });
  }

  Future<void> _runAction(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted)
        setState(
            () => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Duration get _remaining {
    final expiresAt =
        DateTime.tryParse(_selectedSession?['expires_at']?.toString() ?? '');
    if (expiresAt == null) return Duration.zero;
    final remaining = expiresAt.toLocal().difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  String get _countdown {
    final seconds = _remaining.inSeconds;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final sessionOpen = _selectedSession?['is_open'] == true;
    final isCurrent = sessionOpen && _selectedSession != null;
    final count = _records.length;

    return RefreshIndicator(
      onRefresh: _loadSessions,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('تسجيل الحضور',
              style: TextStyle(
                  fontSize: 25, fontWeight: FontWeight.bold, color: kDark)),
          const SizedBox(height: 8),
          const Text(
              'ابدأ جلسة مرتبطة بالمحاضرة؛ رمز QR يتغير عند التجديد وتنتهي صلاحيته حسب المدة المختارة.'),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<int>(
                      value: _selectedLectureId,
                      decoration: const InputDecoration(
                          labelText: 'المقرر والشعبة',
                          border: OutlineInputBorder()),
                      items: widget.lectures.map((lecture) {
                        final id = int.tryParse(lecture['id'].toString());
                        return DropdownMenuItem(
                          value: id,
                          child: Text(
                              '${lecture['course_name']} • ${lecture['department']} • ${lecture['academic_level']}'),
                        );
                      }).toList(),
                      onChanged: isCurrent || _busy
                          ? null
                          : (value) =>
                              setState(() => _selectedLectureId = value),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: _validitySeconds,
                      decoration: const InputDecoration(
                          labelText: 'مدة صلاحية QR',
                          border: OutlineInputBorder()),
                      items: _durations
                          .map((seconds) => DropdownMenuItem(
                              value: seconds,
                              child: Text('${seconds ~/ 60} دقيقة')))
                          .toList(),
                      onChanged: _busy
                          ? null
                          : (value) =>
                              setState(() => _validitySeconds = value ?? 120),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed:
                          _busy || _selectedLectureId == null || isCurrent
                              ? null
                              : _createSession,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('بدء جلسة الحضور'),
                    ),
                  ]),
            ),
          ),
          if (_error != null)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12)),
              child:
                  Text(_error!, style: TextStyle(color: Colors.red.shade800)),
            ),
          if (_busy || _loading) const LinearProgressIndicator(),
          if (_selectedSession != null) ...[
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${_selectedSession!['course_name']} • ${_selectedSession!['department']}',
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: kDark),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                              isCurrent
                                  ? Icons.timer_outlined
                                  : Icons.lock_outline,
                              color: isCurrent && _remaining.inSeconds > 0
                                  ? kPurple
                                  : Colors.grey),
                          const SizedBox(width: 8),
                          Text(isCurrent
                              ? 'الوقت المتبقي: $_countdown'
                              : 'الجلسة مغلقة'),
                          const Spacer(),
                          const Icon(Icons.people_outline, color: kPurple),
                          const SizedBox(width: 6),
                          Text('$count طالب'),
                        ],
                      ),
                      if (isCurrent && _qrPayload != null) ...[
                        const SizedBox(height: 18),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16)),
                            child: QrImageView(data: _qrPayload!, size: 220),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _remaining == Duration.zero
                              ? 'انتهت صلاحية الرمز؛ جدّده قبل مواصلة التسجيل.'
                              : 'امسح الرمز من تطبيق الطالب.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: _remaining == Duration.zero
                                  ? Colors.red
                                  : Colors.black54),
                        ),
                      ] else if (isCurrent) ...[
                        const SizedBox(height: 12),
                        const Text(
                            'لا يُعاد عرض الرمز بعد مغادرة هذه الشاشة. جدّد الرمز لإنشاء QR جديد.',
                            textAlign: TextAlign.center),
                      ],
                      if (isCurrent) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _renewSession,
                              icon: const Icon(Icons.autorenew),
                              label: const Text('تجديد الرمز'),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: _busy ? null : _closeSession,
                              icon: const Icon(Icons.stop_circle_outlined),
                              label: const Text('إغلاق الجلسة'),
                            ),
                          ],
                        ),
                      ],
                    ]),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(
                    child: Text('سجل الطلاب',
                        style: TextStyle(
                            fontSize: 19, fontWeight: FontWeight.bold))),
                IconButton(
                  onPressed: _refreshLive,
                  tooltip: 'تحديث مباشر',
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  onPressed: _exportCsv,
                  tooltip: 'تصدير CSV',
                  icon: const Icon(Icons.download_outlined),
                ),
              ],
            ),
            if (_records.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('لم يسجّل أي طالب حضوره بعد.',
                    textAlign: TextAlign.center),
              )
            else
              ..._records.map((record) {
                final status = record['status']?.toString() ?? 'حاضر';
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: status == 'حاضر'
                          ? Colors.green.shade50
                          : Colors.orange.shade50,
                      child: Icon(Icons.person,
                          color:
                              status == 'حاضر' ? Colors.green : Colors.orange),
                    ),
                    title: Text(record['student_name']?.toString() ?? 'طالب'),
                    subtitle: Text(record['student_number']?.toString() ?? ''),
                    trailing: SizedBox(
                      width: 112,
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: status,
                        items: const ['حاضر', 'متأخر', 'غائب', 'بعذر']
                            .map((value) => DropdownMenuItem(
                                value: value, child: Text(value)))
                            .toList(),
                        onChanged: _busy
                            ? null
                            : (value) {
                                if (value != null && value != status)
                                  _updateStatus(record, value);
                              },
                      ),
                    ),
                  ),
                );
              }),
          ],
          if (_sessions.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text('الجلسات السابقة',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ..._sessions.take(10).map((session) => Card(
                  child: ListTile(
                    onTap: () => _selectSession(session),
                    leading: Icon(
                      session['is_open'] == true
                          ? Icons.qr_code_2
                          : Icons.event_available,
                      color:
                          session['is_open'] == true ? kPurple : Colors.black45,
                    ),
                    title: Text(
                        '${session['course_name']} • ${session['lecture_date']}'),
                    subtitle: Text(
                        '${session['department']} • ${session['attendance_count'] ?? 0} تسجيل'),
                    trailing:
                        Text(session['is_open'] == true ? 'مفتوحة' : 'مغلقة'),
                  ),
                )),
          ],
        ],
      ),
    );
  }
}
