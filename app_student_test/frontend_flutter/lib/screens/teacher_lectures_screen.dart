import 'package:flutter/material.dart';

import '../core/app_constants.dart';
import '../services/django_api_service.dart';

class TeacherLecturesScreen extends StatelessWidget {
  final List<Map<String, dynamic>> lectures;
  final Future<void> Function() onRefresh;
  final ValueChanged<int> onPrepareAttendance;
  final ValueChanged<Map<String, dynamic>> onOpenProgress;
  final DjangoApiService api;

  const TeacherLecturesScreen({
    super.key,
    required this.lectures,
    required this.onRefresh,
    required this.onPrepareAttendance,
    required this.onOpenProgress,
    required this.api,
  });

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'محاضراتي',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
                color: kDark,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'تفاصيل الدروس وحالة التقدم والحضور المرتبطة بقاعدة البيانات.',
            ),
            const SizedBox(height: 16),
            if (lectures.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('لا توجد محاضرات مسندة إلى حساب الأستاذ.'),
                ),
              ),
            ...lectures.asMap().entries.map((entry) {
              final index = entry.key;
              final lecture = entry.value;
              final taught = lecture['is_taught'] == true;
              final completed = lecture['is_completed'] == true;
              final attendance = _map(lecture['attendance_summary']);
              final lectureId = int.tryParse(lecture['id']?.toString() ?? '');
              final highlighted = taught || completed;
              return Card(
                color: highlighted ? const Color(0xFFEAF6EE) : null,
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            backgroundColor: highlighted
                                ? Colors.green.shade100
                                : const Color(0xFFEDE7F6),
                            child: Icon(
                              highlighted
                                  ? Icons.task_alt
                                  : Icons.school_outlined,
                              color: highlighted ? Colors.green : kPurple,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lecture['course_name']?.toString() ??
                                      'المقرر',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 17,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${lecture['lecture_date'] ?? ''} • '
                                  '${lecture['start_time'] ?? ''} - ${lecture['end_time'] ?? ''}',
                                ),
                                Text(
                                  '${lecture['department'] ?? ''} • '
                                  '${lecture['academic_level'] ?? ''} • '
                                  '${lecture['hall'] ?? 'القاعة غير محددة'}',
                                  style: const TextStyle(
                                    color: Colors.black54,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Chip(
                            label: Text(
                              lecture['lesson_status']?.toString() ??
                                  'غير منتهية',
                            ),
                            backgroundColor: highlighted
                                ? Colors.green.shade100
                                : Colors.blueGrey.shade50,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        attendance['session_id'] == null
                            ? 'الحضور: لم تُنشأ جلسة لهذه المحاضرة'
                            : 'الحضور: ${attendance['total'] ?? 0} مسجل • '
                                'حاضر ${attendance['present'] ?? 0} • '
                                'متأخر ${attendance['late'] ?? 0} • '
                                'غائب ${attendance['absent'] ?? 0} • '
                                'بعذر ${attendance['excused'] ?? 0}',
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (highlighted)
                            OutlinedButton.icon(
                              onPressed: () => _showDetails(context, lecture),
                              icon: const Icon(Icons.info_outline),
                              label: const Text('عرض معلومات المحاضرة'),
                            ),
                          if (index == 0 && !completed && lectureId != null)
                            FilledButton.tonalIcon(
                              onPressed: () => onPrepareAttendance(lectureId),
                              icon: const Icon(Icons.fact_check_outlined),
                              label: const Text('تحضير الطلاب'),
                            ),
                          OutlinedButton.icon(
                            onPressed: () => onOpenProgress(lecture),
                            icon: const Icon(Icons.trending_up),
                            label: const Text('رفع التقدم في هذه المحاضرة'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _showChangeRequest(context, lecture),
                            icon: const Icon(Icons.edit_calendar_outlined),
                            label: const Text('طلب تعديل المحاضرة'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ),
      );

  Future<void> _showDetails(
    BuildContext context,
    Map<String, dynamic> lecture,
  ) async {
    final items = (lecture['curriculum_items'] as List? ?? [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final attendance = _map(lecture['attendance_summary']);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          lecture['course_name']?.toString() ?? 'معلومات المحاضرة',
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _detail('التاريخ', lecture['lecture_date']),
                _detail('الشعبة', lecture['department']),
                _detail('الحالة', lecture['lesson_status']),
                const Divider(),
                if (items.isEmpty)
                  const Text(
                    'لا توجد فصول مرتبطة بهذه المحاضرة في قاعدة البيانات.',
                  )
                else
                  ...items.map((item) {
                    final chapter = item['chapter_number'] == null
                        ? item['chapter_title']?.toString() ?? 'الفصل'
                        : 'الفصل ${item['chapter_number']} • '
                            '${item['chapter_title']}';
                    final start = item['page_start'];
                    final end = item['progress_page'] ?? item['page_end'];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['lecture_title']?.toString() ?? chapter,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '$chapter • '
                            '${start == null || end == null ? 'نطاق الصفحات غير محدد' : 'من صفحة $start إلى $end'}',
                          ),
                          if ((item['summary']?.toString() ?? '').isNotEmpty)
                            Text(item['summary'].toString()),
                        ],
                      ),
                    );
                  }),
                const Divider(),
                const Text(
                  'ملخص الحضور',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  attendance['session_id'] == null
                      ? 'لا توجد جلسة حضور مسجلة.'
                      : 'الإجمالي ${attendance['total']}، حاضر ${attendance['present']}، '
                          'متأخر ${attendance['late']}، غائب ${attendance['absent']}، '
                          'بعذر ${attendance['excused']}',
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }

  Future<void> _showChangeRequest(
    BuildContext context,
    Map<String, dynamic> lecture,
  ) async {
    final reason = TextEditingController();
    var type = 'تأجيل';
    final requestReason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (context, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'طلب تعديل محاضرة',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'تأجيل', label: Text('تأجيل')),
                  ButtonSegment(value: 'تبديل', label: Text('تبديل')),
                ],
                selected: {type},
                onSelectionChanged: (value) =>
                    setSheet(() => type = value.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reason,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'سبب الطلب',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(context, reason.text.trim()),
                child: const Text('متابعة'),
              ),
            ],
          ),
        ),
      ),
    );
    reason.dispose();
    if (requestReason == null || requestReason.isEmpty) return;
    try {
      await api.requestLectureChange({
        'lecture': lecture['id'],
        'request_type': type,
        'reason': requestReason,
      });
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال طلب التعديل')),
      );
      await onRefresh();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  Widget _detail(String label, Object? value) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
            '$label: ${value?.toString().isNotEmpty == true ? value : 'غير متاح'}'),
      );

  Map<String, dynamic> _map(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : {};
}
