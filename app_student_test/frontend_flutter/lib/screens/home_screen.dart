import 'package:flutter/material.dart';
import '../core/app_constants.dart';
import '../models/portal_bundle.dart';
import '../widgets/common_widgets.dart';

class HomeScreen extends StatelessWidget {
  final PortalBundle bundle;
  final ValueChanged<int> onNavigate;
  final Future<void> Function() onRefresh;
  final VoidCallback onScan;

  const HomeScreen({
    super.key,
    required this.bundle,
    required this.onNavigate,
    required this.onRefresh,
    required this.onScan,
  });

  @override
  Widget build(BuildContext context) {
    final student = bundle.student;
    final overview = bundle.overview;
    final avg = (overview['average'] as num?)?.toDouble() ?? 0.0;
    final coursesCount = overview['courses_count'] ?? bundle.grades.length;
    final attendanceRate = overview['attendance_rate'] ?? 0;
    final remainingFees = overview['remaining_fees'] ?? 0;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                  colors: [Color(0xFF49347D), Color(0xFF8065C9)]),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('مرحباً بك 👋',
                    style: TextStyle(color: Colors.white70, fontSize: 16)),
                const SizedBox(height: 8),
                Text(student['full_name'] ?? 'طالب',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 27,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text('${student['major']}  •  ${student['academic_level']}',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 16),
                Text(
                  bundle.isDemo
                      ? 'بيانات عرض تجريبية مؤقتة: ${bundle.demoSections.join('، ')}'
                      : 'بياناتك متزامنة مباشرة مع خادم الجامعة',
                  style: const TextStyle(color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionTitle('ملخصك الأكاديمي'),
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _StatCard(
                title: 'المعدل الحالي',
                value: '${avg.toStringAsFixed(1)}%',
                icon: Icons.auto_graph,
                color: const Color(0xFFEDE7F6),
              ),
              _StatCard(
                title: 'المواد الدراسية',
                value: '$coursesCount',
                icon: Icons.menu_book,
                color: const Color(0xFFE3F2FD),
              ),
              _StatCard(
                title: 'نسبة الحضور',
                value: '$attendanceRate%',
                icon: Icons.fact_check,
                color: const Color(0xFFE8F5E9),
              ),
              _StatCard(
                title: 'المتبقي من الرسوم',
                value: '$remainingFees ر.ي',
                icon: Icons.account_balance_wallet,
                color: const Color(0xFFFFF3E0),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const SectionTitle('الوصول السريع'),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _QuickButton(
                  label: 'المحصلة الدراسية',
                  icon: Icons.grade,
                  onTap: () => onNavigate(1)),
              _QuickButton(
                  label: 'استعلام النتائج',
                  icon: Icons.query_stats,
                  onTap: () => onNavigate(2)),
              _QuickButton(
                  label: 'الرسوم والمدفوعات',
                  icon: Icons.payments,
                  onTap: () => onNavigate(3)),
              _QuickButton(
                  label: 'سجل الحضور',
                  icon: Icons.fact_check,
                  onTap: () => onNavigate(4)),
              _QuickButton(
                  label: 'مسح QR للحضور',
                  icon: Icons.qr_code_scanner,
                  onTap: onScan),
              _QuickButton(
                  label: 'الملف الشخصي',
                  icon: Icons.person,
                  onTap: () => onNavigate(5)),
              _QuickButton(
                  label: 'الاختبارات والرسائل',
                  icon: Icons.quiz_outlined,
                  onTap: () => onNavigate(6)),
            ],
          ),
          if (bundle.curriculum.isNotEmpty) ...[
            const SizedBox(height: 24),
            const SectionTitle('تقدم المنهج'),
            const SizedBox(height: 12),
            ...bundle.curriculum.map((item) {
              final start = int.tryParse(item['page_start']?.toString() ?? '');
              final end = int.tryParse(item['page_end']?.toString() ?? '');
              final current =
                  int.tryParse(item['progress_page']?.toString() ?? '');
              final locked = item['is_locked'] == true;
              final progressPercentage = start == null ||
                      end == null ||
                      end < start
                  ? (locked ? 100.0 : null)
                  : locked
                      ? 100.0
                      : current == null
                          ? 0.0
                          : (((current - start + 1) / (end - start + 1)) * 100)
                              .clamp(0, 100)
                              .toDouble();
              final statusColor = locked ? Colors.green : kPurple;
              return Card(
                margin: const EdgeInsets.only(bottom: 9),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${item['course_name'] ?? 'المقرر'} • ${item['chapter_title'] ?? ''}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          if (locked)
                            const Icon(Icons.lock, color: Colors.green),
                        ],
                      ),
                      Text(
                        '${item['lecture_title'] ?? ''} • '
                        '${start == null || end == null ? 'نطاق الصفحات غير محدد' : 'الصفحات $start-$end'}',
                        style: const TextStyle(
                            color: Colors.black54, fontSize: 12),
                      ),
                      Text(
                        '${locked ? 'تم اعتماد الفصل' : current == null ? 'لم يُرفع تقدم بعد' : 'وصل الأستاذ إلى الصفحة $current'}'
                        '${progressPercentage == null ? '' : ' • ${progressPercentage.toStringAsFixed(0)}%'}',
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
          if (overview['attendance_warning'] == true) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: Colors.deepOrange),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تنبيه: اقتربت من الحد الأدنى للحضور '
                      '(${overview['attendance_minimum_rate'] ?? 75}%). راجع سجل الغياب.',
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (bundle.materials.isNotEmpty) ...[
            const SizedBox(height: 24),
            const SectionTitle('محاضر موادك'),
            const SizedBox(height: 14),
            ...bundle.materials.map((material) => InfoTile(
                  icon: Icons.menu_book,
                  title: material['title'].toString(),
                  subtitle:
                      '${material['course_name']} • ${material['department']} • ${material['file_name']}',
                  trailing: material['file_type'].toString().toUpperCase(),
                )),
          ],
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title, value;
  final IconData icon;
  final Color color;
  const _StatCard(
      {required this.title,
      required this.value,
      required this.icon,
      required this.color});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 225,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(18)),
          child: Row(
            children: [
              CircleAvatar(
                  backgroundColor: color, child: Icon(icon, color: kPurple)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            color: Colors.black54, fontSize: 12)),
                    const SizedBox(height: 5),
                    Text(value,
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: kDark)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

class _QuickButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _QuickButton(
      {required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: kPurple,
          padding: const EdgeInsets.all(16),
          side: const BorderSide(color: Color(0xFFD8D0EA)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      );
}
