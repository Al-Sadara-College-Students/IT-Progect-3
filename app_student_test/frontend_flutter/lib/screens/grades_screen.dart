import 'package:flutter/material.dart';

import '../core/app_constants.dart';
import '../models/academic_models.dart';
import '../services/django_api_service.dart';
import '../widgets/common_widgets.dart';

class GradesScreen extends StatelessWidget {
  final DjangoApiService api;
  final Future<void> Function() onRefresh;

  const GradesScreen({
    super.key,
    required this.api,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) => AcademicRecordScreen(
        api: api,
        onRefresh: onRefresh,
        title: 'المحصلة الدراسية',
        subtitle: 'درجات المقررات مرتبة حسب السنة والمستوى والفصل',
        showBreakdown: true,
      );
}

class SemesterResultScreen extends StatelessWidget {
  final DjangoApiService api;
  final Future<void> Function() onRefresh;

  const SemesterResultScreen({
    super.key,
    required this.api,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) => AcademicRecordScreen(
        api: api,
        onRefresh: onRefresh,
        title: 'استعلام النتيجة',
        subtitle: 'اختر السنة والمستوى والفصل لعرض النتيجة والمعدل',
        showBreakdown: false,
      );
}

class AcademicRecordScreen extends StatefulWidget {
  final DjangoApiService api;
  final Future<void> Function() onRefresh;
  final String title;
  final String subtitle;
  final bool showBreakdown;

  const AcademicRecordScreen({
    super.key,
    required this.api,
    required this.onRefresh,
    required this.title,
    required this.subtitle,
    required this.showBreakdown,
  });

  @override
  State<AcademicRecordScreen> createState() => _AcademicRecordScreenState();
}

class _AcademicRecordScreenState extends State<AcademicRecordScreen> {
  StudentAcademicRecord? _record;
  List<AcademicTermRecord> _visibleTerms = [];
  String? _selectedYearLevel;
  String? _selectedTerm;
  int? _selectedCourseId;
  String? _error;
  bool _loading = true;
  bool _filtering = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final record = await widget.api.fetchStudentAcademicRecord();
      if (!mounted) return;
      setState(() {
        _record = record;
        _loading = false;
        if (!record.terms
            .any((term) => _yearLevelKey(term) == _selectedYearLevel)) {
          _selectedYearLevel =
              record.terms.isEmpty ? null : _yearLevelKey(record.terms.first);
        }
        final availableTerms = record.terms
            .where((term) => _yearLevelKey(term) == _selectedYearLevel);
        if (!availableTerms.any((term) => term.key == _selectedTerm)) {
          _selectedTerm =
              availableTerms.isEmpty ? null : availableTerms.first.key;
        }
        final selected = _selectedCatalogTerm();
        if (selected == null ||
            !_hasCourse(selected.courses, _selectedCourseId)) {
          _selectedCourseId = null;
        }
      });
      await _applyFilters(showLoading: false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _refresh() async {
    await widget.onRefresh();
    await _load();
  }

  String _yearLevelKey(AcademicTermRecord term) =>
      '${term.academicYearOrder}|${term.academicYear}|'
      '${term.academicLevelOrder}|${term.academicLevel}';

  AcademicTermRecord? _selectedCatalogTerm() {
    for (final term in _record?.terms ?? const <AcademicTermRecord>[]) {
      if (term.key == _selectedTerm) return term;
    }
    return null;
  }

  bool _hasCourse(List<AcademicCourseGrade> courses, int? courseId) =>
      courseId == null || courses.any((course) => course.courseId == courseId);

  Future<void> _applyFilters({bool showLoading = true}) async {
    final term = _selectedCatalogTerm();
    if (term == null) {
      setState(() {
        _visibleTerms = [];
        _filtering = false;
      });
      return;
    }
    if (showLoading) {
      setState(() {
        _filtering = true;
        _error = null;
      });
    }
    try {
      final filtered = await widget.api.fetchStudentAcademicRecord(
        academicYear: term.academicYear,
        academicLevel: term.academicLevel,
        semester: term.semester,
        courseId: _selectedCourseId == 0 ? null : _selectedCourseId,
      );
      if (!mounted) return;
      setState(() {
        _visibleTerms = filtered.terms;
        _filtering = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _filtering = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Map<String, String> _yearLevelLabel(AcademicTermRecord term) => {
        'key': _yearLevelKey(term),
        'label': [
          term.academicYear,
          if (term.academicLevel.isNotEmpty) term.academicLevel,
        ].join(' • '),
      };

  Color _statusColor(String status) {
    switch (status) {
      case 'ناجح':
        return Colors.green;
      case 'راسب':
        return Colors.red;
      case 'غائب':
        return Colors.orange;
      case 'محروم':
        return Colors.deepPurple;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final terms = _record?.terms ?? const <AcademicTermRecord>[];
    final yearLevels = <String, String>{};
    for (final term in terms) {
      final option = _yearLevelLabel(term);
      yearLevels.putIfAbsent(option['key']!, () => option['label']!);
    }
    final yearLevelTerms = terms
        .where((term) => _yearLevelKey(term) == _selectedYearLevel)
        .toList();
    final catalogTerm = _selectedCatalogTerm();
    AcademicTermRecord? selectedTerm;
    for (final term in _visibleTerms) {
      if (term.key == _selectedTerm) {
        selectedTerm = term;
        break;
      }
    }

    return PageFrame(
      title: widget.title,
      subtitle: widget.subtitle,
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_record?.isDemo == true)
            Card(
              color: Colors.amber.shade50,
              child: const ListTile(
                leading: Icon(Icons.science_outlined, color: Colors.deepOrange),
                title: Text('نتائج تجريبية'),
                subtitle: Text(
                  'بيانات عرض مؤقتة لأن قاعدة البيانات لا تحتوي نتائج لهذا الحساب.',
                ),
              ),
            ),
          if (yearLevels.isNotEmpty)
            DropdownButtonFormField<String>(
              value: yearLevels.containsKey(_selectedYearLevel)
                  ? _selectedYearLevel
                  : yearLevels.keys.first,
              decoration: const InputDecoration(
                labelText: 'السنة والمستوى الدراسي',
                prefixIcon: Icon(Icons.school_outlined),
                border: OutlineInputBorder(),
              ),
              items: yearLevels.entries
                  .map((entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ))
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                final newTerms = terms
                    .where((term) => _yearLevelKey(term) == value)
                    .toList();
                setState(() {
                  _selectedYearLevel = value;
                  _selectedTerm = newTerms.isEmpty ? null : newTerms.first.key;
                  _selectedCourseId = null;
                });
                _applyFilters();
              },
            ),
          if (yearLevelTerms.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: yearLevelTerms.any((term) => term.key == _selectedTerm)
                  ? _selectedTerm
                  : yearLevelTerms.first.key,
              decoration: const InputDecoration(
                labelText: 'الفصل الدراسي',
                prefixIcon: Icon(Icons.calendar_month_outlined),
                border: OutlineInputBorder(),
              ),
              items: yearLevelTerms
                  .map((term) => DropdownMenuItem(
                        value: term.key,
                        child: Text(term.semester),
                      ))
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _selectedTerm = value;
                  _selectedCourseId = null;
                });
                _applyFilters();
              },
            ),
          ],
          if (catalogTerm != null) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: catalogTerm.courses.any(
                        (course) => course.courseId == _selectedCourseId,
                      ) &&
                      _selectedCourseId != null
                  ? '$_selectedCourseId'
                  : 'all',
              decoration: const InputDecoration(
                labelText: 'المادة',
                prefixIcon: Icon(Icons.menu_book_outlined),
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem(
                  value: 'all',
                  child: Text('كل مواد الفصل'),
                ),
                ...catalogTerm.courses.map(
                  (course) => DropdownMenuItem(
                    value: '${course.courseId}',
                    child: Text(course.courseName),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  _selectedCourseId = value == null || value == 'all'
                      ? null
                      : int.tryParse(value);
                });
                _applyFilters();
              },
            ),
          ],
          if (_loading) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
          if (_filtering) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                  TextButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          if (!_loading && _error == null && terms.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'لا توجد نتائج أكاديمية مسجلة لهذا الحساب.',
                textAlign: TextAlign.center,
              ),
            ),
          if (!_loading &&
              !_filtering &&
              _error == null &&
              terms.isNotEmpty &&
              selectedTerm == null)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'لا توجد نتائج مطابقة للاختيارات المحددة.',
                textAlign: TextAlign.center,
              ),
            ),
          if (selectedTerm != null) ...[
            const SizedBox(height: 16),
            _averageSummary(selectedTerm),
            const SizedBox(height: 16),
            const SectionTitle('مواد الفصل'),
            const SizedBox(height: 8),
            ...selectedTerm.courses.map(_courseCard),
          ],
        ],
      ),
    );
  }

  Widget _averageSummary(AcademicTermRecord term) => Row(
        children: [
          Expanded(
            child: _averageCard(
              'المعدل الفصلي',
              term.semesterAverage,
              kPurple,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _averageCard(
              'المعدل التراكمي',
              term.cumulativeAverage,
              Colors.teal,
            ),
          ),
        ],
      );

  Widget _averageCard(String title, double value, Color color) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(15),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 6),
            Text(
              '${value.toStringAsFixed(2)}%',
              style: TextStyle(
                color: color,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );

  Widget _courseCard(AcademicCourseGrade course) {
    final color = _statusColor(course.status);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    course.courseName,
                    style: const TextStyle(
                      color: kDark,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '${course.grade.toStringAsFixed(1)} / ${course.maxGrade.toStringAsFixed(1)}',
                  style: const TextStyle(
                    color: kPurple,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${course.courseCode} • ${course.creditHours} ساعات معتمدة',
                    style: const TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                ),
                Text(
                  course.status,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (course.percentage / 100).clamp(0.0, 1.0).toDouble(),
              minHeight: 7,
              color: color,
              borderRadius: BorderRadius.circular(7),
            ),
            if (widget.showBreakdown || _selectedCourseId != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _scoreChip('التكاليف', course.assignments),
                  _scoreChip('الحضور', course.attendanceScore),
                  _scoreChip('العملي', course.practical),
                  _scoreChip('النظري', course.theoretical),
                  _scoreChip('المشاركة', course.participation),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _scoreChip(String title, double value) => Chip(
        label: Text('$title: ${value.toStringAsFixed(1)}'),
        backgroundColor: const Color(0xFFF3F0F9),
        visualDensity: VisualDensity.compact,
      );
}
