import 'package:flutter/material.dart';

import '../core/app_constants.dart';
import '../models/academic_models.dart';
import '../services/django_api_service.dart';

class TeacherCurriculumScreen extends StatefulWidget {
  final DjangoApiService api;
  final Map<String, dynamic>? initialLecture;
  final Future<void> Function()? onProgressUpdated;

  const TeacherCurriculumScreen({
    super.key,
    required this.api,
    this.initialLecture,
    this.onProgressUpdated,
  });

  @override
  State<TeacherCurriculumScreen> createState() =>
      _TeacherCurriculumScreenState();
}

class _TeacherCurriculumScreenState extends State<TeacherCurriculumScreen> {
  TeacherCurriculumData? _data;
  List<CurriculumItem> _items = [];
  int? _selectedCourseId;
  String? _selectedChapterKey;
  String? _selectedSectionKey;
  int? _selectedPage;
  bool _loading = true;
  bool _saving = false;
  bool _initialSelectionApplied = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<CurriculumItem> get _courseItems =>
      _items.where((item) => item.courseId == _selectedCourseId).toList();

  List<CurriculumItem> get _chapters {
    final seen = <String>{};
    final chapters =
        _courseItems.where((item) => seen.add(item.chapterKey)).toList();
    chapters.sort((a, b) {
      final aNumber = a.chapterNumber ?? 1 << 30;
      final bNumber = b.chapterNumber ?? 1 << 30;
      final number = aNumber.compareTo(bNumber);
      if (number != 0) return number;
      return (a.pageStart ?? 1 << 30).compareTo(b.pageStart ?? 1 << 30);
    });
    return chapters;
  }

  List<CurriculumItem> get _chapterSections => _courseItems
      .where((item) => item.chapterKey == _selectedChapterKey)
      .toList();

  TeacherCurriculumCourse? get _selectedCourse {
    for (final course in _courses) {
      if (course.id == _selectedCourseId) return course;
    }
    return null;
  }

  List<SectionTarget> get _sections {
    if (_selectedChapterKey == null) {
      return _selectedCourse?.sections ?? const [];
    }
    final sections = <String, SectionTarget>{};
    for (final item in _chapterSections) {
      final section = SectionTarget(
        department: item.department,
        academicLevel: item.academicLevel,
      );
      sections.putIfAbsent(section.key, () => section);
    }
    return sections.values.toList()..sort((a, b) => a.label.compareTo(b.label));
  }

  CurriculumItem? get _activeItem {
    for (final item in _chapterSections) {
      if (item.sectionKey == _selectedSectionKey) return item;
    }
    return null;
  }

  List<_CourseHistoryEntry> get _courseSectionHistory {
    if (_selectedCourseId == null || _selectedSectionKey == null) {
      return const [];
    }
    final entries = <_CourseHistoryEntry>[];
    for (final item in _items.where(
      (candidate) =>
          candidate.courseId == _selectedCourseId &&
          candidate.sectionKey == _selectedSectionKey,
    )) {
      entries.addAll(
        item.history.map((entry) => _CourseHistoryEntry(item, entry)),
      );
    }
    entries.sort((a, b) {
      final aDate = a.history.createdAt;
      final bDate = b.history.createdAt;
      if (aDate == null || bDate == null) {
        return a.history.id.compareTo(b.history.id);
      }
      return aDate.compareTo(bDate);
    });
    return entries;
  }

  List<TeacherCurriculumCourse> get _courses => _data?.courses ?? const [];

  void _selectCourse(int? courseId) {
    _selectedCourseId = courseId;
    _selectedChapterKey = null;
    _selectedSectionKey = null;
    if (_chapters.isNotEmpty) {
      _selectFirstChapter();
    } else {
      _selectFirstSection();
    }
  }

  void _selectFirstChapter() {
    final chapters = _chapters;
    final progressed = _courseItems
        .where((item) => !item.isLocked && item.progressPage != null)
        .toList()
      ..sort((a, b) {
        final aDate = a.history.isEmpty ? null : a.history.last.createdAt;
        final bDate = b.history.isEmpty ? null : b.history.last.createdAt;
        if (aDate == null || bDate == null) {
          final chapter =
              (a.chapterNumber ?? 0).compareTo(b.chapterNumber ?? 0);
          if (chapter != 0) return chapter;
          return (a.pageStart ?? 0).compareTo(b.pageStart ?? 0);
        }
        return aDate.compareTo(bDate);
      });
    if (progressed.isNotEmpty) {
      final current = progressed.last;
      _selectedChapterKey = current.chapterKey;
      _selectedSectionKey = current.sectionKey;
      _selectedPage = current.progressPage;
      return;
    }

    final openChapters = chapters.where((item) => !item.isLocked).toList();
    final firstAvailable = openChapters.isEmpty ? null : openChapters.first;
    _selectedChapterKey = firstAvailable?.chapterKey ??
        (chapters.isEmpty ? null : chapters.last.chapterKey);
    _selectFirstSection();
  }

  void _selectFirstSection() {
    final sections = _sections;
    _selectedSectionKey = sections.isEmpty ? null : sections.first.key;
    _selectedPage = _activeItem?.progressPage ?? _activeItem?.pageStart;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.fetchTeacherCurriculum();
      if (!mounted) return;
      setState(() {
        _data = data;
        _items = data.items;
        if (widget.initialLecture != null && !_initialSelectionApplied) {
          _selectInitialLecture();
          _initialSelectionApplied = true;
        } else if (!_courses.any((item) => item.id == _selectedCourseId)) {
          _selectCourse(_courses.isEmpty ? null : _courses.first.id);
        } else {
          if (!_chapters
              .any((item) => item.chapterKey == _selectedChapterKey)) {
            _selectFirstChapter();
          } else if (!_sections.any(
            (section) => section.key == _selectedSectionKey,
          )) {
            _selectFirstSection();
          }
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _selectInitialLecture() {
    final lecture = widget.initialLecture!;
    final courseId = int.tryParse(lecture['course_id']?.toString() ?? '');
    _selectCourse(
      _courses.any((item) => item.id == courseId)
          ? courseId
          : (_courses.isEmpty ? null : _courses.first.id),
    );

    final section = _selectedCourse?.sections.where(
      (candidate) =>
          candidate.department == lecture['department']?.toString() &&
          candidate.academicLevel == lecture['academic_level']?.toString(),
    );
    if (section != null && section.isNotEmpty) {
      _selectedSectionKey = section.first.key;
    }
    final targetItems = _courseItems
        .where((item) =>
            item.department == lecture['department']?.toString() &&
            item.academicLevel == lecture['academic_level']?.toString())
        .toList();
    if (targetItems.isEmpty) return;
    _selectedSectionKey = targetItems.first.sectionKey;
    final lectureId = int.tryParse(lecture['id']?.toString() ?? '');
    final linkedItems = targetItems
        .where((item) => item.lectureId == lectureId && !item.isLocked)
        .toList();
    final plannedItems = (lecture['curriculum_items'] as List? ?? [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .where((item) => item['is_locked'] != true)
        .map((item) => int.tryParse(item['id']?.toString() ?? ''))
        .whereType<int>()
        .toSet();
    final matchingItems = targetItems
        .where((item) =>
            !item.isLocked &&
            (linkedItems.any((linked) => linked.id == item.id) ||
                plannedItems.contains(item.id)))
        .toList();
    if (matchingItems.isNotEmpty) {
      final match = matchingItems.first;
      _selectedChapterKey = match.chapterKey;
      _selectedPage = match.progressPage ?? match.pageStart;
      return;
    }
    final orderedItems = targetItems.where((item) => !item.isLocked).toList()
      ..sort((a, b) {
        final chapter =
            (a.chapterNumber ?? 1 << 30).compareTo(b.chapterNumber ?? 1 << 30);
        if (chapter != 0) return chapter;
        return (a.pageStart ?? 1 << 30).compareTo(b.pageStart ?? 1 << 30);
      });
    final nextItem =
        orderedItems.isEmpty ? targetItems.last : orderedItems.first;
    _selectedChapterKey = nextItem.chapterKey;
    _selectedPage = nextItem.progressPage ?? nextItem.pageStart;
  }

  Future<void> _saveProgress() async {
    final item = _activeItem;
    final page = _selectedPage;
    if (item == null || page == null || item.isLocked || item.isDemo) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.updateCurriculumProgress(
        item.id,
        page,
        lectureId: _activeLectureId(item),
      );
      await _load();
      await widget.onProgressUpdated?.call();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              page == item.pageEnd
                  ? 'تم اعتماد الفصل وإقفاله.'
                  : 'تم حفظ التقدم حتى الصفحة $page.',
            ),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  int? _activeLectureId(CurriculumItem item) {
    final lecture = widget.initialLecture;
    if (lecture == null ||
        int.tryParse(lecture['course_id']?.toString() ?? '') != item.courseId ||
        lecture['department']?.toString() != item.department ||
        lecture['academic_level']?.toString() != item.academicLevel) {
      return null;
    }
    return int.tryParse(lecture['id']?.toString() ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final item = _activeItem;
    final wide = MediaQuery.sizeOf(context).width >= 1050;
    final controls = _buildControls(item);
    final history = _buildHistoryPanel(item);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text(
            'الخطة والتقدم',
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: kDark,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'اختر المقرر والفصل والشعبة، ثم حدّد الصفحة التي وصلت إليها.',
          ),
          const SizedBox(height: 16),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: controls),
                const SizedBox(width: 18),
                SizedBox(width: 350, child: history),
              ],
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [controls, const SizedBox(height: 12), history],
            ),
        ],
      ),
    );
  }

  Widget _buildControls(CurriculumItem? activeItem) {
    final courses = _courses;
    final chapters = _chapters;
    final sections = _sections;
    final start = activeItem?.pageStart;
    final end = activeItem?.pageEnd;
    final sliderStart = activeItem?.progressPage != null &&
            start != null &&
            activeItem!.progressPage! > start
        ? activeItem.progressPage
        : start;
    final sliderPage = activeItem == null || sliderStart == null || end == null
        ? null
        : (_selectedPage ?? sliderStart).clamp(sliderStart, end).toInt();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loading || _saving)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
        if (courses.isEmpty && !_loading)
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('لا توجد مقررات مسندة إلى حساب الأستاذ.'),
            ),
          )
        else ...[
          _courseProgressSummary(),
          DropdownButtonFormField<int>(
            value: courses.any((item) => item.id == _selectedCourseId)
                ? _selectedCourseId
                : null,
            decoration: const InputDecoration(
              labelText: 'المقرر',
              border: OutlineInputBorder(),
            ),
            items: courses
                .map((course) => DropdownMenuItem<int>(
                      value: course.id,
                      child:
                          Text('${course.courseName} • ${course.courseCode}'),
                    ))
                .toList(),
            onChanged: _saving
                ? null
                : (value) => setState(() => _selectCourse(value)),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: chapters.any(
              (chapter) => chapter.chapterKey == _selectedChapterKey,
            )
                ? _selectedChapterKey
                : null,
            decoration: const InputDecoration(
              labelText: 'الفصل',
              border: OutlineInputBorder(),
            ),
            items: chapters
                .map((chapter) => DropdownMenuItem<String>(
                      value: chapter.chapterKey,
                      child: Text(_chapterLabel(chapter)),
                    ))
                .toList(),
            onChanged: _saving
                ? null
                : (value) {
                    setState(() {
                      _selectedChapterKey = value;
                      _selectFirstSection();
                    });
                  },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: sections.any(
              (section) => section.key == _selectedSectionKey,
            )
                ? _selectedSectionKey
                : null,
            decoration: const InputDecoration(
              labelText: 'القسم',
              border: OutlineInputBorder(),
            ),
            items: sections
                .map((section) => DropdownMenuItem<String>(
                      value: section.key,
                      child: Text(section.label),
                    ))
                .toList(),
            onChanged: _saving
                ? null
                : (value) => setState(() {
                      _selectedSectionKey = value;
                      _selectedPage =
                          _activeItem?.progressPage ?? _activeItem?.pageStart;
                    }),
          ),
          if (chapters.isEmpty && !_loading)
            const Card(
              child: ListTile(
                title: Text(
                  'لا توجد فصول مهيأة لهذا المقرر في قاعدة البيانات.',
                ),
              ),
            ),
          if (activeItem == null && chapters.isNotEmpty && !_loading)
            const Card(
              child: ListTile(
                title: Text(
                  'تعذّر مطابقة الفصل مع الشعبة المختارة؛ تحقق من ربط بيانات الخطة.',
                ),
              ),
            ),
          if (activeItem != null)
            _buildProgressCard(activeItem, sliderStart, end, sliderPage),
        ],
      ],
    );
  }

  Widget _courseProgressSummary() {
    final courses = _courses;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: courses.map((course) {
        final percentage = course.progressPercentage.clamp(0, 100);
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 38,
                  height: 38,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: percentage / 100,
                        strokeWidth: 4,
                      ),
                      Text(
                        '${percentage.toStringAsFixed(0)}%',
                        style: const TextStyle(fontSize: 9),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 9),
                Text(
                  course.courseName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildProgressCard(
    CurriculumItem item,
    int? sliderStart,
    int? end,
    int? sliderPage,
  ) {
    final locked = item.isLocked;
    final pageRangeReady = item.pageStart != null &&
        sliderStart != null &&
        end != null &&
        end >= sliderStart;
    final singlePage = pageRangeReady && sliderStart == end;
    return Card(
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _chapterLabel(item),
              style: const TextStyle(
                color: kDark,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (item.lectureTitle.isNotEmpty &&
                item.lectureTitle != item.chapterTitle)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  item.lectureTitle,
                  style: const TextStyle(color: Colors.black54),
                ),
              ),
            if (item.summary.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(item.summary),
              ),
            const SizedBox(height: 14),
            if (pageRangeReady) ...[
              Text(
                '${item.chapterTitle}: آخر صفحة محفوظة ${item.progressPage ?? item.pageStart}، '
                'ونهاية الفصل $end',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (!singlePage)
                Slider(
                  min: sliderStart.toDouble(),
                  max: end.toDouble(),
                  divisions: end - sliderStart,
                  value: (sliderPage ?? sliderStart).toDouble(),
                  label: 'صفحة ${sliderPage ?? sliderStart}',
                  onChanged: locked || _saving || item.isDemo
                      ? null
                      : (value) =>
                          setState(() => _selectedPage = value.round()),
                )
              else
                const Text('هذا الفصل محدد بصفحة واحدة.'),
              Text(
                locked
                    ? 'تم اعتماد الفصل حتى الصفحة ${item.progressPage ?? end}.'
                    : 'صفحة التقدم: ${sliderPage ?? item.progressPage ?? item.pageStart}',
                textAlign: TextAlign.center,
              ),
              if (!locked) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _saving || item.isDemo || sliderPage == null
                      ? null
                      : _saveProgress,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: Text(
                    sliderPage == end
                        ? 'اعتماد الفصل كاملاً'
                        : 'حفظ التقدم حتى الصفحة ${sliderPage ?? sliderStart}',
                  ),
                ),
              ],
            ] else
              const Text(
                'لم يُحدد نطاق صفحات لهذا الفصل؛ لا يمكن رفع التقدم حتى تجهزه الإدارة.',
                style: TextStyle(color: Colors.deepOrange),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryPanel(CurriculumItem? item) {
    final history = _courseSectionHistory;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.history, color: kPurple),
                SizedBox(width: 8),
                Text(
                  'سجل رفع التقدم للمقرر والقسم',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (history.any((entry) => entry.history.isDemo))
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'السجل الظاهر مثال مؤقت لأن سجل الرفع الحقيقي فارغ.',
                  style: TextStyle(color: Colors.deepOrange),
                ),
              ),
            if (item == null)
              const Text('اختر مقرراً وفصلاً وقسماً لعرض السجل.')
            else if (history.isEmpty)
              const Text('لم تُسجل عمليات رفع لهذا الفصل بعد.')
            else
              ...List.generate(history.length, (index) {
                final record = history[index];
                final entry = record.history;
                final curriculumItem = record.item;
                final end = curriculumItem.pageEnd;
                final completion = end == null ||
                        curriculumItem.pageStart == null
                    ? '${entry.progressPercentage.toStringAsFixed(1)}%'
                    : entry.currentPage >= end
                        ? 'اكتمل الفصل'
                        : '${entry.progressPercentage.toStringAsFixed(1)}% من الفصل';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    child: Text('${index + 1}'),
                  ),
                  title: Text(
                    'المرة ${_ordinal(index + 1)}: ${curriculumItem.chapterTitle}، '
                    'تم الوصول إلى الصفحة '
                    '${entry.currentPage} ($completion)',
                  ),
                  subtitle: Text(_dateLabel(entry.createdAt)),
                );
              }),
          ],
        ),
      ),
    );
  }

  String _chapterLabel(CurriculumItem item) {
    final number = item.chapterNumber;
    final prefix = number == null ? item.chapterTitle : 'الفصل رقم $number';
    if (item.lectureTitle.isEmpty || item.lectureTitle == item.chapterTitle) {
      return prefix;
    }
    return '$prefix • ${item.lectureTitle}';
  }

  String _ordinal(int number) {
    const ordinals = {
      1: 'الأولى',
      2: 'الثانية',
      3: 'الثالثة',
      4: 'الرابعة',
      5: 'الخامسة',
      6: 'السادسة',
      7: 'السابعة',
      8: 'الثامنة',
      9: 'التاسعة',
      10: 'العاشرة',
    };
    return ordinals[number] ?? '$number';
  }

  String _dateLabel(DateTime? date) {
    if (date == null) return 'تاريخ الرفع غير متاح';
    final local = date.toLocal();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} '
        '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
  }
}

class _CourseHistoryEntry {
  final CurriculumItem item;
  final CurriculumProgressHistory history;

  const _CourseHistoryEntry(this.item, this.history);
}
