class SectionTarget {
  final String department;
  final String academicLevel;

  const SectionTarget({required this.department, required this.academicLevel});

  factory SectionTarget.fromJson(Map<String, dynamic> json) => SectionTarget(
        department: json['department']?.toString() ?? '',
        academicLevel: json['academic_level']?.toString() ?? '',
      );

  Map<String, String> toJson() => {
        'department': department,
        'academic_level': academicLevel,
      };

  String get key => '$department::$academicLevel';
  String get label => '$department • $academicLevel';
}

class TeacherCurriculumCourse {
  final int id;
  final String courseName;
  final String courseCode;
  final double progressPercentage;
  final List<SectionTarget> sections;

  const TeacherCurriculumCourse({
    required this.id,
    required this.courseName,
    required this.courseCode,
    required this.progressPercentage,
    required this.sections,
  });

  factory TeacherCurriculumCourse.fromJson(Map<String, dynamic> json) =>
      TeacherCurriculumCourse(
        id: int.parse(json['id'].toString()),
        courseName: json['course_name']?.toString() ?? '',
        courseCode: json['course_code']?.toString() ?? '',
        progressPercentage: _asDouble(json['progress_percentage']),
        sections:
            _mapList(json['sections']).map(SectionTarget.fromJson).toList(),
      );
}

class TeacherCurriculumData {
  final List<TeacherCurriculumCourse> courses;
  final List<CurriculumItem> items;

  const TeacherCurriculumData({required this.courses, required this.items});

  factory TeacherCurriculumData.fromJson(Map<String, dynamic> json) =>
      TeacherCurriculumData(
        courses: _mapList(json['courses'])
            .map(TeacherCurriculumCourse.fromJson)
            .toList(),
        items: _mapList(json['items']).map(CurriculumItem.fromJson).toList(),
      );
}

class CurriculumProgressHistory {
  final int id;
  final int currentPage;
  final double progressPercentage;
  final DateTime? createdAt;
  final bool isDemo;

  const CurriculumProgressHistory({
    required this.id,
    required this.currentPage,
    required this.progressPercentage,
    required this.createdAt,
    required this.isDemo,
  });

  factory CurriculumProgressHistory.fromJson(Map<String, dynamic> json) =>
      CurriculumProgressHistory(
        id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
        currentPage: int.tryParse(json['current_page']?.toString() ?? '') ?? 0,
        progressPercentage: _asDouble(json['progress_percentage']),
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
        isDemo: json['is_demo'] == true,
      );
}

class CurriculumItem {
  final int id;
  final int courseId;
  final int? lectureId;
  final String courseName;
  final String courseCode;
  final String department;
  final String academicLevel;
  final String lectureTitle;
  final String chapterTitle;
  final String summary;
  final int? chapterNumber;
  final int? pageStart;
  final int? pageEnd;
  final int? progressPage;
  final String status;
  final bool isLocked;
  final double courseProgressPercentage;
  final List<CurriculumProgressHistory> history;
  final bool isDemo;

  const CurriculumItem({
    required this.id,
    required this.courseId,
    required this.lectureId,
    required this.courseName,
    required this.courseCode,
    required this.department,
    required this.academicLevel,
    required this.lectureTitle,
    required this.chapterTitle,
    required this.summary,
    required this.chapterNumber,
    required this.pageStart,
    required this.pageEnd,
    required this.progressPage,
    required this.status,
    required this.isLocked,
    required this.courseProgressPercentage,
    required this.history,
    required this.isDemo,
  });

  factory CurriculumItem.fromJson(Map<String, dynamic> json) => CurriculumItem(
        id: int.parse(json['id'].toString()),
        courseId: int.parse(json['course'].toString()),
        lectureId: int.tryParse(json['lecture']?.toString() ?? ''),
        courseName: json['course_name']?.toString() ?? '',
        courseCode: json['course_code']?.toString() ?? '',
        department: json['department']?.toString() ?? '',
        academicLevel: json['academic_level']?.toString() ?? '',
        lectureTitle: json['lecture_title']?.toString() ?? '',
        chapterTitle: json['chapter_title']?.toString() ?? '',
        summary: json['summary']?.toString() ?? '',
        chapterNumber: int.tryParse(json['chapter_number']?.toString() ?? ''),
        pageStart: int.tryParse(json['page_start']?.toString() ?? ''),
        pageEnd: int.tryParse(json['page_end']?.toString() ?? ''),
        progressPage: int.tryParse(json['progress_page']?.toString() ?? ''),
        status: json['status']?.toString() ?? 'جاري الدراسة',
        isLocked: json['is_locked'] == true,
        courseProgressPercentage: _asDouble(json['course_progress_percentage']),
        history: _mapList(json['history'])
            .map(CurriculumProgressHistory.fromJson)
            .toList(),
        isDemo: json['is_demo'] == true,
      );

  String get sectionKey => '$courseId::$department::$academicLevel';
  String get chapterKey =>
      '${chapterNumber ?? chapterTitle}::$chapterTitle::$lectureTitle';

  String get pageLabel {
    if (pageStart == null && pageEnd == null) return 'الصفحات غير محددة';
    if (pageStart == pageEnd || pageEnd == null)
      return 'صفحة ${pageStart ?? pageEnd}';
    return 'الصفحات $pageStart–$pageEnd';
  }
}

class MockExam {
  final int id;
  final String courseName;
  final String courseCode;
  final String description;
  final int questionCount;
  final int? chapterStart;
  final int? chapterEnd;
  final DateTime? createdAt;
  final List<SectionTarget> targets;
  final bool isDemo;

  const MockExam({
    required this.id,
    required this.courseName,
    required this.courseCode,
    required this.description,
    required this.questionCount,
    required this.chapterStart,
    required this.chapterEnd,
    required this.createdAt,
    this.targets = const [],
    this.isDemo = false,
  });

  factory MockExam.fromJson(Map<String, dynamic> json) => MockExam(
        id: int.parse(json['id'].toString()),
        courseName: json['course_name']?.toString() ?? '',
        courseCode: json['course_code']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        questionCount:
            int.tryParse(json['question_count']?.toString() ?? '') ?? 0,
        chapterStart: int.tryParse(json['chapter_start']?.toString() ?? ''),
        chapterEnd: int.tryParse(json['chapter_end']?.toString() ?? ''),
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
        targets: _mapList(json['target_sections'])
            .map(SectionTarget.fromJson)
            .toList(),
        isDemo: json['is_demo'] == true,
      );
}

class MockExamQuestion {
  final int id;
  final int position;
  final String type;
  final String text;
  final List<Map<String, dynamic>> options;

  const MockExamQuestion({
    required this.id,
    required this.position,
    required this.type,
    required this.text,
    required this.options,
  });

  factory MockExamQuestion.fromJson(Map<String, dynamic> json) =>
      MockExamQuestion(
        id: int.parse(json['id'].toString()),
        position: int.tryParse(json['position']?.toString() ?? '') ?? 0,
        type: json['question_type']?.toString() ?? 'mcq',
        text: json['question_text']?.toString() ?? '',
        options: _mapList(json['options']),
      );
}

class AnnouncementAttachment {
  final int id;
  final String name;
  final String contentType;
  final int size;

  const AnnouncementAttachment({
    required this.id,
    required this.name,
    required this.contentType,
    required this.size,
  });

  factory AnnouncementAttachment.fromJson(Map<String, dynamic> json) =>
      AnnouncementAttachment(
        id: int.parse(json['id'].toString()),
        name: json['original_name']?.toString() ?? '',
        contentType: json['content_type']?.toString() ?? '',
        size: int.tryParse(json['file_size']?.toString() ?? '') ?? 0,
      );
}

class GeneralAnnouncement {
  final int id;
  final String teacherName;
  final String message;
  final DateTime? createdAt;
  final List<SectionTarget> targets;
  final List<AnnouncementAttachment> attachments;

  const GeneralAnnouncement({
    required this.id,
    required this.teacherName,
    required this.message,
    required this.createdAt,
    required this.targets,
    required this.attachments,
  });

  factory GeneralAnnouncement.fromJson(Map<String, dynamic> json) =>
      GeneralAnnouncement(
        id: int.parse(json['id'].toString()),
        teacherName: json['teacher_name']?.toString() ?? '',
        message: json['message']?.toString() ?? '',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
        targets: _mapList(json['targets']).map(SectionTarget.fromJson).toList(),
        attachments: _mapList(json['attachments'])
            .map(AnnouncementAttachment.fromJson)
            .toList(),
      );
}

class AcademicCourseGrade {
  final int id;
  final int courseId;
  final String courseName;
  final String courseCode;
  final int creditHours;
  final double grade;
  final double maxGrade;
  final double percentage;
  final String status;
  final double assignments;
  final double attendanceScore;
  final double practical;
  final double theoretical;
  final double participation;

  const AcademicCourseGrade({
    required this.id,
    required this.courseId,
    required this.courseName,
    required this.courseCode,
    required this.creditHours,
    required this.grade,
    required this.maxGrade,
    required this.percentage,
    required this.status,
    required this.assignments,
    required this.attendanceScore,
    required this.practical,
    required this.theoretical,
    required this.participation,
  });

  factory AcademicCourseGrade.fromJson(Map<String, dynamic> json) =>
      AcademicCourseGrade(
        id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
        courseId: int.tryParse(json['course_id']?.toString() ?? '') ?? 0,
        courseName: json['course_name']?.toString() ?? '',
        courseCode: json['course_code']?.toString() ?? '',
        creditHours:
            int.tryParse(json['course_credit_hours']?.toString() ?? '') ?? 0,
        grade: _asDouble(json['grade']),
        maxGrade: _asDouble(json['max_grade']),
        percentage: _asDouble(json['grade_percentage']),
        status: json['status']?.toString() ?? '',
        assignments: _asDouble(json['assignments']),
        attendanceScore: _asDouble(json['attendance_score']),
        practical: _asDouble(json['practical']),
        theoretical: _asDouble(json['theoretical']),
        participation: _asDouble(json['participation']),
      );
}

class AcademicTermRecord {
  final String key;
  final String academicYear;
  final int academicYearOrder;
  final String academicLevel;
  final int academicLevelOrder;
  final String semester;
  final int semesterOrder;
  final String label;
  final double semesterAverage;
  final double cumulativeAverage;
  final List<AcademicCourseGrade> courses;

  const AcademicTermRecord({
    required this.key,
    required this.academicYear,
    required this.academicYearOrder,
    required this.academicLevel,
    required this.academicLevelOrder,
    required this.semester,
    required this.semesterOrder,
    required this.label,
    required this.semesterAverage,
    required this.cumulativeAverage,
    required this.courses,
  });

  factory AcademicTermRecord.fromJson(Map<String, dynamic> json) =>
      AcademicTermRecord(
        key: json['key']?.toString() ?? '',
        academicYear: json['academic_year']?.toString() ?? '',
        academicYearOrder:
            int.tryParse(json['academic_year_order']?.toString() ?? '') ?? 0,
        academicLevel: json['academic_level']?.toString() ?? '',
        academicLevelOrder:
            int.tryParse(json['academic_level_order']?.toString() ?? '') ?? 0,
        semester: json['semester']?.toString() ?? '',
        semesterOrder:
            int.tryParse(json['semester_order']?.toString() ?? '') ?? 0,
        label: json['label']?.toString() ?? '',
        semesterAverage: _asDouble(json['semester_average']),
        cumulativeAverage: _asDouble(json['cumulative_average']),
        courses: _mapList(json['courses'])
            .map(AcademicCourseGrade.fromJson)
            .toList(),
      );
}

class StudentAcademicRecord {
  final List<AcademicTermRecord> terms;
  final double cumulativeAverage;
  final bool isDemo;

  const StudentAcademicRecord({
    required this.terms,
    required this.cumulativeAverage,
    required this.isDemo,
  });

  factory StudentAcademicRecord.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] is Map
        ? Map<String, dynamic>.from(json['summary'] as Map)
        : <String, dynamic>{};
    final terms =
        _mapList(json['terms']).map(AcademicTermRecord.fromJson).toList()
          ..sort((a, b) {
            final year = a.academicYearOrder.compareTo(b.academicYearOrder);
            if (year != 0) return year;
            final level = a.academicLevelOrder.compareTo(b.academicLevelOrder);
            if (level != 0) return level;
            final semester = a.semesterOrder.compareTo(b.semesterOrder);
            if (semester != 0) return semester;
            return a.label.compareTo(b.label);
          });
    return StudentAcademicRecord(
      terms: terms,
      cumulativeAverage: _asDouble(summary['cumulative_average']),
      isDemo: json['is_demo'] == true,
    );
  }
}

double _asDouble(dynamic value) => value is num
    ? value.toDouble()
    : double.tryParse(value?.toString() ?? '') ?? 0;

List<Map<String, dynamic>> _mapList(dynamic value) {
  if (value is! List) return const [];
  return value.map((item) => Map<String, dynamic>.from(item as Map)).toList();
}
