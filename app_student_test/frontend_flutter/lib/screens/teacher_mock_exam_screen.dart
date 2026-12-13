import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/app_constants.dart';
import '../models/academic_models.dart';
import '../services/django_api_service.dart';

class TeacherMockExamScreen extends StatefulWidget {
  final DjangoApiService api;

  const TeacherMockExamScreen({super.key, required this.api});

  @override
  State<TeacherMockExamScreen> createState() => _TeacherMockExamScreenState();
}

class _TeacherMockExamScreenState extends State<TeacherMockExamScreen> {
  final _description = TextEditingController();
  List<Map<String, dynamic>> _courses = [];
  List<MockExam> _exams = [];
  int? _courseId;
  int? _chapterStart;
  int? _chapterEnd;
  final Set<String> _selectedSections = {};
  String? _filename;
  Uint8List? _fileBytes;
  String? _error;
  bool _loading = true;
  bool _uploading = false;
  bool _isDemo = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait([
        widget.api.fetchTeacherAcademicOptions(),
        widget.api.fetchTeacherMockExams(),
      ]);
      final options = Map<String, dynamic>.from(values[0] as Map);
      final courses = (options['exam_courses'] as List? ?? [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _exams = values[1] as List<MockExam>;
        _isDemo = options['is_demo'] == true;
        if (_courseId == null ||
            !courses.any((course) => course['id'] == _courseId)) {
          _courseId = courses.isEmpty
              ? null
              : int.tryParse(courses.first['id'].toString());
        }
        final chapters = _course?['chapters'] as List? ?? [];
        final numbers = chapters
            .map((chapter) => int.tryParse(
                Map<String, dynamic>.from(chapter as Map)['number'].toString()))
            .whereType<int>()
            .toList()
          ..sort();
        _chapterStart = numbers.isEmpty ? null : numbers.first;
        _chapterEnd = numbers.isEmpty ? null : numbers.last;
        _selectedSections.clear();
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Map<String, dynamic>? get _course {
    for (final item in _courses) {
      if (int.tryParse(item['id'].toString()) == _courseId) return item;
    }
    return null;
  }

  List<SectionTarget> get _courseSections {
    final raw = _course?['sections'];
    if (raw is! List) return const [];
    return raw
        .map((item) =>
            SectionTarget.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  List<Map<String, dynamic>> get _courseChapters {
    final raw = _course?['chapters'];
    if (raw is! List) return const [];
    return raw.map((item) => Map<String, dynamic>.from(item as Map)).toList()
      ..sort((a, b) => int.parse(a['number'].toString())
          .compareTo(int.parse(b['number'].toString())));
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'docx'],
        withData: true,
        allowMultiple: false,
      );
      if (result == null) return;
      final file = result.files.single;
      if (file.bytes == null) {
        _showMessage('تعذر قراءة الملف من الجهاز.');
        return;
      }
      if (file.size > 10 * 1024 * 1024) {
        _showMessage('الحد الأقصى لحجم الملف 10 ميغابايت.');
        return;
      }
      setState(() {
        _filename = file.name;
        _fileBytes = file.bytes;
        _error = null;
      });
    } catch (error) {
      _showMessage('تعذر اختيار الملف: $error');
    }
  }

  void _toggleAll(bool? selected) {
    setState(() {
      _selectedSections
        ..clear()
        ..addAll(selected == true
            ? _courseSections.map((section) => section.key)
            : const <String>[]);
    });
  }

  Future<void> _upload() async {
    if (_courseId == null ||
        _chapterStart == null ||
        _chapterEnd == null ||
        _fileBytes == null ||
        _filename == null) {
      _showMessage('اختر المقرر ونطاق الفصول والملف أولاً.');
      return;
    }
    if (_isDemo || _courseId == 0) {
      _showMessage('بيانات العرض تجريبية ولا يمكن نشر اختبار بها.');
      return;
    }
    if (_selectedSections.isEmpty) {
      _showMessage('حدد شعبة واحدة على الأقل.');
      return;
    }
    if (_description.text.trim().isEmpty) {
      _showMessage('أدخل وصفاً توضيحياً للاختبار.');
      return;
    }
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      await widget.api.uploadMockExam(
        courseId: _courseId!,
        chapterStart: _chapterStart!,
        chapterEnd: _chapterEnd!,
        description: _description.text.trim(),
        targetSections: _courseSections
            .where((section) => _selectedSections.contains(section.key))
            .toList(),
        filename: _filename!,
        bytes: _fileBytes!,
      );
      _description.clear();
      setState(() {
        _filename = null;
        _fileBytes = null;
        _selectedSections.clear();
      });
      await _load();
      _showMessage(
          'تم تحليل الاختبار ونشره للشعب المحددة. لم يُحفظ الملف الأصلي.');
    } catch (error) {
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final sections = _courseSections;
    final chapters = _courseChapters;
    final selectedAll =
        sections.isNotEmpty && _selectedSections.length == sections.length;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('رفع اختبار تجريبي',
              style: TextStyle(
                  fontSize: 25, fontWeight: FontWeight.bold, color: kDark)),
          const SizedBox(height: 8),
          const Text(
              'لا يظهر الملف الأصلي للطالب. تُستخرج الأسئلة والإجابات في الخادم وتُحجب مفاتيح الإجابة أثناء الحل.'),
          if (_isDemo)
            Card(
              color: Colors.amber.shade50,
              child: const ListTile(
                leading: Icon(Icons.science_outlined, color: Colors.deepOrange),
                title: Text('خيارات عرض تجريبية'),
                subtitle: Text(
                  'المقرر والفصول أمثلة مؤقتة؛ اعتمد الفصول الحقيقية في الخطة قبل نشر اختبار.',
                ),
              ),
            ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<int>(
                      value: _courseId,
                      decoration: const InputDecoration(
                          labelText: 'المقرر من الخطة المعتمدة',
                          border: OutlineInputBorder()),
                      items: _courses.map((course) {
                        final id = int.tryParse(course['id'].toString());
                        return DropdownMenuItem(
                            value: id,
                            child: Text(
                                '${course['course_name']} • ${course['course_code']}'));
                      }).toList(),
                      onChanged: _uploading
                          ? null
                          : (value) => setState(() {
                                _courseId = value;
                                _selectedSections.clear();
                                final numbers = _courseChapters
                                    .map((chapter) => int.tryParse(
                                        chapter['number'].toString()))
                                    .whereType<int>()
                                    .toList();
                                _chapterStart =
                                    numbers.isEmpty ? null : numbers.first;
                                _chapterEnd =
                                    numbers.isEmpty ? null : numbers.last;
                              }),
                    ),
                    if (_courses.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text(
                            'لا توجد فصول معتمدة للاختبارات؛ أضف إعداد الخطة الحقيقية أولاً.',
                            style: TextStyle(color: Colors.deepOrange)),
                      ),
                    if (_courses.isNotEmpty && chapters.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Text(
                          'لا توجد فصول مرقمة ومعتمدة لهذا المقرر؛ راجع إعداد chapter_number للخطة.',
                          style: TextStyle(color: Colors.deepOrange),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: chapters.any((chapter) =>
                                    int.tryParse(
                                        chapter['number'].toString()) ==
                                    _chapterStart)
                                ? _chapterStart
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'من الفصل رقم',
                              border: OutlineInputBorder(),
                            ),
                            items: chapters.map((chapter) {
                              final number =
                                  int.parse(chapter['number'].toString());
                              return DropdownMenuItem(
                                value: number,
                                child: Text('$number • ${chapter['title']}'),
                              );
                            }).toList(),
                            onChanged: _uploading || _isDemo
                                ? null
                                : (value) => setState(() {
                                      _chapterStart = value;
                                      if (value != null &&
                                          (_chapterEnd == null ||
                                              _chapterEnd! < value)) {
                                        _chapterEnd = value;
                                      }
                                    }),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: chapters.any((chapter) =>
                                    int.tryParse(
                                        chapter['number'].toString()) ==
                                    _chapterEnd)
                                ? _chapterEnd
                                : null,
                            decoration: const InputDecoration(
                              labelText: 'إلى الفصل رقم',
                              border: OutlineInputBorder(),
                            ),
                            items: chapters.where((chapter) {
                              final number =
                                  int.tryParse(chapter['number'].toString());
                              return number != null &&
                                  (_chapterStart == null ||
                                      number >= _chapterStart!);
                            }).map((chapter) {
                              final number =
                                  int.parse(chapter['number'].toString());
                              return DropdownMenuItem(
                                value: number,
                                child: Text('$number • ${chapter['title']}'),
                              );
                            }).toList(),
                            onChanged: _uploading || _isDemo
                                ? null
                                : (value) =>
                                    setState(() => _chapterEnd = value),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _description,
                      maxLength: 500,
                      decoration: const InputDecoration(
                          labelText: 'وصف الاختبار',
                          hintText: 'اختبار تجريبي على المحاضرات السابقة',
                          border: OutlineInputBorder()),
                    ),
                    if (sections.isNotEmpty) ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: selectedAll,
                        title:
                            const Text('تحديد جميع الشعب المتاحة لهذا المقرر'),
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: _uploading ? null : _toggleAll,
                      ),
                      ...sections.map((section) => CheckboxListTile(
                            contentPadding:
                                const EdgeInsetsDirectional.only(start: 18),
                            value: _selectedSections.contains(section.key),
                            title: Text(section.label),
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: _uploading
                                ? null
                                : (value) => setState(() {
                                      if (value == true) {
                                        _selectedSections.add(section.key);
                                      } else {
                                        _selectedSections.remove(section.key);
                                      }
                                    }),
                          )),
                    ],
                    OutlinedButton.icon(
                      onPressed: _uploading ? null : _pickFile,
                      icon: const Icon(Icons.attach_file),
                      label: Text(_filename ?? 'اختيار PDF أو DOCX محلول'),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _uploading ||
                              _courses.isEmpty ||
                              _isDemo ||
                              chapters.isEmpty
                          ? null
                          : _upload,
                      icon: const Icon(Icons.publish),
                      label: const Text('تحليل ونشر الاختبار'),
                    ),
                  ]),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          if (_loading || _uploading) const LinearProgressIndicator(),
          const SizedBox(height: 16),
          const Text('الاختبارات المنشورة',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          ..._exams.map((exam) => Card(
                child: ListTile(
                  leading: const CircleAvatar(
                      backgroundColor: Color(0xFFEDE7F6),
                      child: Icon(Icons.quiz_outlined, color: kPurple)),
                  title:
                      Text('${exam.courseName} • ${exam.questionCount} سؤال'),
                  subtitle: Text(
                    '${exam.description}\n'
                    '${exam.chapterStart == null ? '' : 'الفصول ${exam.chapterStart} إلى ${exam.chapterEnd} • '}'
                    '${exam.targets.map((section) => section.label).join('، ')}'
                    '${exam.isDemo ? '\nبيانات عرض تجريبية' : ''}',
                  ),
                ),
              )),
          if (!_loading && _exams.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('لا توجد اختبارات منشورة بعد.',
                  textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }
}
