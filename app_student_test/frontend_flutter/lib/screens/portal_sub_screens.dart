import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../core/app_constants.dart';
import '../core/platform_helper.dart';
import '../models/portal_bundle.dart';
import '../widgets/common_widgets.dart';

class FeesScreen extends StatelessWidget {
  final List<Map<String, dynamic>> fees;
  final List<Map<String, dynamic>> payments;
  final Future<void> Function() onRefresh;

  const FeesScreen({
    super.key,
    required this.fees,
    required this.payments,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final total = fees.fold<double>(0,
        (s, e) => s + (num.tryParse(e['amount'].toString())?.toDouble() ?? 0));
    final paid = fees.fold<double>(
        0,
        (s, e) =>
            s + (num.tryParse(e['paid_amount'].toString())?.toDouble() ?? 0));
    final remaining = total - paid;
    final paymentRate =
        total <= 0 ? 0.0 : (paid / total).clamp(0.0, 1.0).toDouble();

    final Map<String, double> monthlyTotals = {};
    for (final p in payments) {
      final date = p['payment_date'].toString();
      final key = date.length >= 7 ? date.substring(0, 7) : date;
      monthlyTotals[key] = (monthlyTotals[key] ?? 0) +
          (num.tryParse(p['amount'].toString())?.toDouble() ?? 0);
    }
    final sortedMonths = monthlyTotals.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return PageFrame(
      title: 'الرسوم الدراسية',
      subtitle: 'ملخص الرسوم والمبالغ المسددة والمتبقية وسجل الدفعات',
      onRefresh: onRefresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fees.any((fee) => fee['is_demo'] == true))
            Card(
              color: Colors.amber.shade50,
              child: const ListTile(
                leading: Icon(Icons.science_outlined, color: Colors.deepOrange),
                title: Text('بيانات رسوم تجريبية'),
                subtitle: Text(
                  'القيم للعرض فقط لأن قاعدة البيانات لا تحتوي رسوماً لهذا الحساب.',
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: _moneyCard(
                  'إجمالي الرسوم',
                  total,
                  paymentRate,
                  kPurple,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _moneyCard(
                  'المبلغ المسدد',
                  paid,
                  paymentRate,
                  Colors.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _moneyCard(
            'المبلغ المتبقي',
            remaining,
            paymentRate,
            Colors.deepOrange,
          ),
          const SizedBox(height: 20),
          const SectionTitle('الدفعات حسب الشهر'),
          const SizedBox(height: 12),
          ...sortedMonths.map((month) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: const Color(0xFFEDE7F6),
                    borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    Expanded(
                        child: Text(formatArabicMonth(month),
                            style: const TextStyle(
                                color: kDark, fontWeight: FontWeight.bold))),
                    Text('${monthlyTotals[month]!.toStringAsFixed(0)} ر.ي',
                        style: const TextStyle(
                            color: kPurple, fontWeight: FontWeight.bold)),
                  ],
                ),
              )),
          if (payments.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'لا توجد دفعات مسجلة بعد. يتم تحديث السجل من قاعدة البيانات عند السحب للتحديث.',
                ),
              ),
            ),
          const SizedBox(height: 18),
          const SectionTitle('سجل الدفعات'),
          const SizedBox(height: 12),
          ...payments.map((p) => InfoTile(
                icon: Icons.payments_outlined,
                title: p['title'].toString(),
                subtitle: '${p['payment_date']} • ${p['method'] ?? 'نقداً'}',
                trailing: '${p['amount']} ر.ي',
              )),
          const SizedBox(height: 18),
          const SectionTitle('تفاصيل الرسوم'),
          const SizedBox(height: 12),
          ...fees.map((fee) {
            final amount =
                num.tryParse(fee['amount']?.toString() ?? '')?.toDouble() ?? 0;
            final amountPaid =
                num.tryParse(fee['paid_amount']?.toString() ?? '')
                        ?.toDouble() ??
                    0;
            final feeRate = amount <= 0
                ? 0.0
                : (amountPaid / amount).clamp(0.0, 1.0).toDouble();
            final feeRemaining = amount - amountPaid;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${fee['description']?.toString() ?? 'رسوم دراسية'}'
                      '${fee['is_demo'] == true ? ' • تجريبي' : ''}',
                      style: const TextStyle(
                        color: kDark,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'تاريخ الاستحقاق: ${fee['due_date'] ?? 'غير محدد'}',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                            child: Text('الإجمالي: ${_formatMoney(amount)}')),
                        Expanded(
                            child: Text('المسدد: ${_formatMoney(amountPaid)}')),
                        Expanded(
                            child:
                                Text('المتبقي: ${_formatMoney(feeRemaining)}')),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: feeRate,
                      minHeight: 8,
                      color: Colors.green,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'نسبة التسديد ${(feeRate * 100).toStringAsFixed(1)}%',
                      textAlign: TextAlign.end,
                      style:
                          const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _moneyCard(
    String title,
    double amount,
    double paymentRate,
    Color color,
  ) =>
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 8),
            Text(_formatMoney(amount),
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.bold, color: kDark)),
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: paymentRate,
              minHeight: 7,
              color: color,
              borderRadius: BorderRadius.circular(7),
            ),
            const SizedBox(height: 4),
            Text(
              'نسبة التسديد ${(paymentRate * 100).toStringAsFixed(1)}%',
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ],
        ),
      );

  String _formatMoney(double amount) => '${amount.toStringAsFixed(2)} ر.ي';
}

class AttendanceScreen extends StatefulWidget {
  final List<Map<String, dynamic>> attendance;
  final Future<void> Function() onRefresh;

  const AttendanceScreen(
      {super.key, required this.attendance, required this.onRefresh});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  String? selectedCourseId;

  String _attendanceDateTime(Map<String, dynamic> record) {
    final rawDate = record['attendance_date']?.toString() ?? '';
    final date = DateTime.tryParse(rawDate);
    final weekdays = [
      '',
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    final dateLabel = date == null
        ? (rawDate.isEmpty ? 'تاريخ غير متوفر' : rawDate)
        : '${weekdays[date.weekday]} • '
            '${date.day.toString().padLeft(2, '0')}/'
            '${date.month.toString().padLeft(2, '0')}/${date.year}';

    final recordedAt = DateTime.tryParse(
      record['recorded_at']?.toString() ?? '',
    )?.toLocal();
    final rawTime =
        recordedAt == null ? record['attendance_time']?.toString() : null;
    final timeLabel = recordedAt != null
        ? '${recordedAt.hour.toString().padLeft(2, '0')}:'
            '${recordedAt.minute.toString().padLeft(2, '0')}'
        : rawTime != null && rawTime.isNotEmpty
            ? rawTime.substring(0, rawTime.length >= 5 ? 5 : rawTime.length)
            : 'وقت التسجيل غير مسجل';

    return '$dateLabel • $timeLabel';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'حاضر':
        return Colors.green;
      case 'متأخر':
        return Colors.orange;
      case 'بعذر':
        return Colors.blue;
      default:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Map<String, List<Map<String, dynamic>>> byCourse = {};
    for (final item in widget.attendance) {
      final key = item['course_id']?.toString() ??
          item['course_name']?.toString() ??
          'unknown';
      byCourse.putIfAbsent(key, () => []).add(item);
    }
    final courses = byCourse.entries.toList()
      ..sort((a, b) => (a.value.first['course_name']?.toString() ?? '')
          .compareTo(b.value.first['course_name']?.toString() ?? ''));
    final activeCourseId =
        byCourse.containsKey(selectedCourseId) ? selectedCourseId : null;
    final visibleCourses = activeCourseId == null
        ? courses
        : courses.where((entry) => entry.key == activeCourseId).toList();
    final items = visibleCourses.expand((entry) => entry.value).toList();
    final present = items.where((e) => e['status'] == 'حاضر').length;
    final late = items.where((e) => e['status'] == 'متأخر').length;
    final absent = items.where((e) => e['status'] == 'غائب').length;
    final excused = items.where((e) => e['status'] == 'بعذر').length;

    return PageFrame(
      title: 'الحضور والغياب',
      subtitle: 'سجل مرتب حسب المقرر مع تاريخ ووقت كل حضور مسجل',
      onRefresh: widget.onRefresh,
      child: Column(
        children: [
          DropdownButtonFormField<String>(
            value: activeCourseId,
            decoration: InputDecoration(
              labelText: 'تصفية حسب المادة',
              prefixIcon: const Icon(Icons.filter_list),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
            items: [
              const DropdownMenuItem<String>(
                value: null,
                child: Text('جميع المواد'),
              ),
              ...courses.map((entry) => DropdownMenuItem(
                    value: entry.key,
                    child: Text(
                      entry.value.first['course_name']?.toString() ?? 'مقرر',
                    ),
                  )),
            ],
            onChanged: (v) {
              setState(() => selectedCourseId = v);
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _statusCard('حاضر', present, Colors.green)),
              const SizedBox(width: 12),
              Expanded(child: _statusCard('غائب', absent, Colors.red)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _statusCard('متأخر', late, Colors.orange)),
              const SizedBox(width: 12),
              Expanded(child: _statusCard('بعذر', excused, Colors.blue)),
            ],
          ),
          if (visibleCourses.isNotEmpty) ...[
            const SizedBox(height: 18),
            const SectionTitle('سجل كل مقرر'),
            const SizedBox(height: 8),
            ...visibleCourses.map((course) {
              final records = course.value;
              final name = records.first['course_name']?.toString() ?? 'مقرر';
              final coursePresent = records
                  .where((record) =>
                      record['status'] == 'حاضر' || record['status'] == 'متأخر')
                  .length;
              final counted =
                  records.where((record) => record['status'] != 'بعذر').length;
              final rate = counted == 0 ? 0.0 : coursePresent / counted;
              return Card(
                margin: const EdgeInsets.only(bottom: 14),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Text(name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold))),
                          Text(
                              '${(rate * 100).round()}% • $coursePresent/$counted'),
                        ]),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                            value: rate,
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(8)),
                        const Divider(height: 24),
                        ...records.map((record) {
                          final status = record['status']?.toString() ?? '';
                          final color = _statusColor(status);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.event_available, color: color),
                            title: Text(_attendanceDateTime(record)),
                            subtitle: Text('حالة الحضور: $status'),
                            trailing: Icon(
                              status == 'حاضر' || status == 'متأخر'
                                  ? Icons.check_circle_outline
                                  : status == 'بعذر'
                                      ? Icons.info_outline
                                      : Icons.cancel_outlined,
                              color: color,
                            ),
                          );
                        }),
                      ]),
                ),
              );
            }),
          ],
          if (widget.attendance.isNotEmpty && visibleCourses.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('لا توجد سجلات حضور للمادة المختارة.'),
            ),
          if (widget.attendance.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('لا توجد سجلات حضور محفوظة لهذا الحساب.'),
            ),
        ],
      ),
    );
  }

  Widget _statusCard(String title, int count, Color color) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(
          children: [
            Text('$count',
                style: TextStyle(
                    fontSize: 26, fontWeight: FontWeight.bold, color: color)),
            Text(title),
          ],
        ),
      );
}

class ProfileScreen extends StatelessWidget {
  final PortalBundle bundle;
  const ProfileScreen({super.key, required this.bundle});

  @override
  Widget build(BuildContext context) {
    final student = bundle.student;
    Uint8List? imageBytes;
    final img = student['profile_image_base64'];
    if (img is String && img.isNotEmpty) {
      try {
        imageBytes = base64Decode(img);
      } catch (_) {}
    }

    return PageFrame(
      title: 'الملف الشخصي',
      subtitle: 'بياناتك الجامعية المسجلة في النظام',
      child: Column(
        children: [
          CircleAvatar(
            radius: 42,
            backgroundColor: const Color(0xFFEDE7F6),
            backgroundImage:
                imageBytes == null ? null : MemoryImage(imageBytes),
            child: imageBytes == null
                ? const Icon(Icons.person, size: 48, color: kPurple)
                : null,
          ),
          const SizedBox(height: 14),
          Text(student['full_name'] ?? '',
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          InfoTile(
              icon: Icons.badge_outlined,
              title: 'الرقم الجامعي',
              subtitle: student['student_number'] ?? ''),
          InfoTile(
              icon: Icons.credit_card_outlined,
              title: 'رقم الهوية',
              subtitle: student['national_id'] ?? 'غير مضاف'),
          InfoTile(
              icon: Icons.calendar_month_outlined,
              title: 'تاريخ الميلاد',
              subtitle: student['birth_date'] ?? 'غير مضاف'),
          InfoTile(
              icon: Icons.people_outline,
              title: 'الجنس',
              subtitle: student['gender'] ?? 'ذكر'),
          InfoTile(
              icon: Icons.email_outlined,
              title: 'البريد الإلكتروني',
              subtitle: student['email'] ?? ''),
          InfoTile(
              icon: Icons.phone_outlined,
              title: 'رقم الهاتف',
              subtitle: student['phone'] ?? 'غير مضاف'),
          InfoTile(
              icon: Icons.location_on_outlined,
              title: 'العنوان',
              subtitle: student['address'] ?? 'غير مضاف'),
          InfoTile(
              icon: Icons.account_balance_outlined,
              title: 'الكلية',
              subtitle: student['college'] ?? 'غير مضاف'),
          InfoTile(
              icon: Icons.category_outlined,
              title: 'القسم العلمي',
              subtitle: student['department'] ?? 'غير مضاف'),
          InfoTile(
              icon: Icons.school_outlined,
              title: 'التخصص',
              subtitle: student['major'] ?? ''),
          InfoTile(
              icon: Icons.layers_outlined,
              title: 'المستوى الدراسي',
              subtitle: student['academic_level'] ?? ''),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                onPressed: () => printRegistrationHtml(student),
                icon: const Icon(Icons.print_outlined),
                label: const Text('طباعة استمارة التسجيل'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    downloadJsonBackup(context, jsonEncode(bundle.toJson())),
                icon: const Icon(Icons.cloud_download_outlined),
                label: const Text('تنزيل نسخة احتياطية JSON'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
