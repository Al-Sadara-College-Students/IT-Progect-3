import 'dart:convert';
import 'dart:typed_data';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:http/http.dart' as http;
import '../core/app_constants.dart';
import '../models/academic_models.dart';
import '../models/portal_bundle.dart';

class DjangoApiService {
  final Box _box = Hive.box(kBoxName);

  String? get token => _box.get('jwt_token')?.toString();

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (token != null && token!.isNotEmpty)
          'Authorization': 'Bearer $token',
      };

  Future<http.Response> _get(Uri uri) async {
    try {
      return await http.get(uri, headers: _headers);
    } on http.ClientException catch (error) {
      throw Exception(
        'تعذر الاتصال بخادم Django. تحقق من اتصال الشبكة وعنوان API. ($error)',
      );
    }
  }

  Future<Map<String, dynamic>> login(String email, String password,
      {String role = 'student'}) async {
    final res = await http.post(
      Uri.parse('$kApiBaseUrl/api/auth/login/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(
          {'email': email.trim(), 'password': password, 'role': role}),
    );
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode == 200) {
      await _box.put('jwt_token', data['token']);
      await _box.put('user_role', data['role'] ?? role);
      if (role == 'teacher') {
        await _box.put('cached_user', data['teacher']);
        await _box.put('cached_teacher', data['teacher']);
        return {
          'role': 'teacher',
          'teacher': Map<String, dynamic>.from(data['teacher'])
        };
      }
      await _box.put('cached_student', data['student']);
      await _box.put('cached_user', data['student']);
      return {
        'role': 'student',
        'student': Map<String, dynamic>.from(data['student'])
      };
    }
    throw Exception(data['message'] ?? 'فشل تسجيل الدخول');
  }

  Future<Map<String, dynamic>> register(Map<String, dynamic> payload) async {
    final res = await http.post(
      Uri.parse('$kApiBaseUrl/api/auth/register/'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(payload),
    );
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode == 201) {
      await _box.put('jwt_token', data['token']);
      await _box.put('cached_student', data['student']);
      await _box.put('cached_user', data['student']);
      await _box.put('user_role', 'student');
      return Map<String, dynamic>.from(data['student']);
    }
    throw Exception(data['message'] ?? 'تعذر إنشاء الحساب');
  }

  Future<PortalBundle> fetchBundle() async {
    final res = await _get(Uri.parse('$kApiBaseUrl/api/student/bundle/'));

    if (res.statusCode == 401) {
      await logout();
      throw Exception('انتهت الجلسة، يرجى تسجيل الدخول مجدداً');
    }
    if (res.statusCode >= 500) {
      throw Exception(
        'خطأ داخلي من خادم Django أو قاعدة البيانات '
        '(HTTP ${res.statusCode}).',
      );
    }
    if (res.statusCode != 200) {
      throw Exception('تعذر جلب البيانات من الخادم (${res.statusCode})');
    }

    final decoded =
        Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)));
    return PortalBundle.fromJson(decoded);
  }

  Future<StudentAcademicRecord> fetchStudentAcademicRecord({
    String? academicYear,
    String? academicLevel,
    String? semester,
    int? courseId,
  }) async {
    final queryParameters = <String, String>{
      if (academicYear != null && academicYear.isNotEmpty)
        'academic_year': academicYear,
      if (academicLevel != null && academicLevel.isNotEmpty)
        'academic_level': academicLevel,
      if (semester != null && semester.isNotEmpty) 'semester': semester,
      if (courseId != null) 'course_id': '$courseId',
    };
    final uri = Uri.parse('$kApiBaseUrl/api/student/academic-record/').replace(
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
    final response = await _get(uri);
    if (response.statusCode == 401) {
      await logout();
      throw Exception('انتهت الجلسة، يرجى تسجيل الدخول مجدداً');
    }
    final data = _readJson(response);
    if (response.statusCode == 200) {
      return StudentAcademicRecord.fromJson(data);
    }
    throw Exception(_responseMessage(data, 'تعذر تحميل السجل الأكاديمي'));
  }

  Future<void> markAllNotificationsRead() async {
    final res = await http.post(
      Uri.parse('$kApiBaseUrl/api/student/notifications/read-all/'),
      headers: _headers,
    );
    if (res.statusCode == 401) {
      await logout();
      throw Exception('انتهت الجلسة، يرجى تسجيل الدخول مجدداً');
    }
    if (res.statusCode != 200) {
      throw Exception('تعذر تحديث الإشعارات (${res.statusCode})');
    }
  }

  Future<void> logout() async {
    await _box.delete('jwt_token');
    await _box.delete('cached_student');
    await _box.delete('cached_teacher');
    await _box.delete('cached_user');
    await _box.delete('user_role');
    await _box.delete('cached_bundle');
  }

  Future<Map<String, dynamic>> fetchTeacherBundle() async {
    final res = await _get(Uri.parse('$kApiBaseUrl/api/teacher/bundle/'));
    final data = _readJson(res);
    if (res.statusCode == 200) return Map<String, dynamic>.from(data);
    if (res.statusCode == 401) await logout();
    throw Exception(data['message'] ?? 'تعذر تحميل لوحة الأستاذ');
  }

  Map<String, dynamic> _readJson(http.Response response) {
    if (response.statusCode >= 500) {
      throw Exception(
        'خطأ داخلي من خادم Django أو قاعدة البيانات '
        '(HTTP ${response.statusCode}).',
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map<String, dynamic>) return decoded;
    throw const FormatException('استجابة الخادم غير صالحة');
  }

  String _responseMessage(Map<String, dynamic> data, String fallback) {
    final message = data['message'];
    if (message is String && message.isNotEmpty) return message;
    final errors = data['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final first = errors.values.first;
      if (first is List && first.isNotEmpty) return first.first.toString();
    }
    return fallback;
  }

  Future<List<Map<String, dynamic>>> fetchAttendanceSessions(
      {int? lectureId}) async {
    final uri =
        Uri.parse('$kApiBaseUrl/api/teacher/attendance/sessions/').replace(
      queryParameters: lectureId == null ? null : {'lecture_id': '$lectureId'},
    );
    final response = await _get(uri);
    if (response.statusCode == 401) {
      await logout();
      throw Exception('انتهت الجلسة، يرجى تسجيل الدخول مجدداً');
    }
    if (response.statusCode != 200) {
      throw Exception(
          _responseMessage(_readJson(response), 'تعذر تحميل جلسات الحضور'));
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List)
      throw const FormatException('قائمة جلسات الحضور غير صالحة');
    return data.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<Map<String, dynamic>> createAttendanceSession(
      int lectureId, int validitySeconds) async {
    final response = await http.post(
      Uri.parse('$kApiBaseUrl/api/teacher/attendance/sessions/'),
      headers: _headers,
      body: jsonEncode(
          {'lecture_id': lectureId, 'validity_seconds': validitySeconds}),
    );
    final data = _readJson(response);
    if (response.statusCode == 201) return data;
    throw Exception(_responseMessage(data, 'تعذر بدء جلسة الحضور'));
  }

  Future<Map<String, dynamic>> fetchAttendanceSession(int sessionId) async {
    final response = await _get(
      Uri.parse('$kApiBaseUrl/api/teacher/attendance/sessions/$sessionId/'),
    );
    final data = _readJson(response);
    if (response.statusCode == 200) return data;
    throw Exception(_responseMessage(data, 'تعذر تحميل سجل الجلسة'));
  }

  Future<Map<String, dynamic>> renewAttendanceSession(
      int sessionId, int validitySeconds) async {
    final response = await http.post(
      Uri.parse(
          '$kApiBaseUrl/api/teacher/attendance/sessions/$sessionId/renew/'),
      headers: _headers,
      body: jsonEncode({'validity_seconds': validitySeconds}),
    );
    final data = _readJson(response);
    if (response.statusCode == 200) return data;
    throw Exception(_responseMessage(data, 'تعذر تجديد رمز الحضور'));
  }

  Future<Map<String, dynamic>> closeAttendanceSession(int sessionId) async {
    final response = await http.post(
      Uri.parse(
          '$kApiBaseUrl/api/teacher/attendance/sessions/$sessionId/close/'),
      headers: _headers,
    );
    final data = _readJson(response);
    if (response.statusCode == 200) return data;
    throw Exception(_responseMessage(data, 'تعذر إغلاق جلسة الحضور'));
  }

  Future<Map<String, dynamic>> updateSessionAttendance(
      int sessionId, int recordId, String attendanceStatus) async {
    final response = await http.patch(
      Uri.parse(
          '$kApiBaseUrl/api/teacher/attendance/sessions/$sessionId/records/$recordId/'),
      headers: _headers,
      body: jsonEncode({'status': attendanceStatus}),
    );
    final data = _readJson(response);
    if (response.statusCode == 200) return data;
    throw Exception(_responseMessage(data, 'تعذر تعديل حالة الحضور'));
  }

  Future<Map<String, dynamic>> scanAttendance(
      int sessionId, String qrToken) async {
    final response = await http.post(
      Uri.parse('$kApiBaseUrl/api/student/attendance/scan/'),
      headers: _headers,
      body: jsonEncode({'session_id': sessionId, 'token': qrToken}),
    );
    final data = _readJson(response);
    if (response.statusCode == 201) return data;
    throw Exception(_responseMessage(data, 'تعذر تسجيل الحضور'));
  }

  Future<Uint8List> exportAttendanceCsv({int? lectureId}) async {
    final uri =
        Uri.parse('$kApiBaseUrl/api/teacher/attendance/export/').replace(
      queryParameters: lectureId == null ? null : {'lecture_id': '$lectureId'},
    );
    final response = await _get(uri);
    if (response.statusCode == 200) return response.bodyBytes;
    throw Exception(
        _responseMessage(_readJson(response), 'تعذر تصدير سجل الحضور'));
  }

  Future<TeacherCurriculumData> fetchTeacherCurriculum() async {
    final response = await _get(
      Uri.parse('$kApiBaseUrl/api/teacher/curriculum/'),
    );
    if (response.statusCode != 200) {
      throw Exception(
          _responseMessage(_readJson(response), 'تعذر تحميل المنهج'));
    }
    final data = _readJson(response);
    return TeacherCurriculumData.fromJson(data);
  }

  Future<CurriculumItem> updateCurriculumProgress(
    int itemId,
    int currentPage, {
    int? lectureId,
  }) async {
    final response = await http.patch(
      Uri.parse('$kApiBaseUrl/api/teacher/curriculum/$itemId/'),
      headers: _headers,
      body: jsonEncode({
        'current_page': currentPage,
        if (lectureId != null) 'lecture_id': lectureId,
      }),
    );
    final data = _readJson(response);
    if (response.statusCode == 200) return CurriculumItem.fromJson(data);
    throw Exception(_responseMessage(data, 'تعذر اعتماد التقدم'));
  }

  Future<Map<String, dynamic>> fetchTeacherAcademicOptions() async {
    final response = await _get(
      Uri.parse('$kApiBaseUrl/api/teacher/academic-options/'),
    );
    final data = _readJson(response);
    if (response.statusCode == 200) return data;
    throw Exception(_responseMessage(data, 'تعذر تحميل المواد والأقسام'));
  }

  Future<List<MockExam>> fetchTeacherMockExams() async {
    final response = await _get(
      Uri.parse('$kApiBaseUrl/api/teacher/mock-exams/'),
    );
    if (response.statusCode != 200) {
      throw Exception(
          _responseMessage(_readJson(response), 'تعذر تحميل الاختبارات'));
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List)
      throw const FormatException('قائمة الاختبارات غير صالحة');
    return data
        .map(
            (item) => MockExam.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  Future<MockExam> uploadMockExam({
    required int courseId,
    required int chapterStart,
    required int chapterEnd,
    required String description,
    required List<SectionTarget> targetSections,
    required String filename,
    required Uint8List bytes,
  }) async {
    final response = await _multipartPost(
      Uri.parse('$kApiBaseUrl/api/teacher/mock-exams/'),
      fields: {
        'course_id': '$courseId',
        'chapter_start': '$chapterStart',
        'chapter_end': '$chapterEnd',
        'description': description,
        'target_sections': jsonEncode(
            targetSections.map((section) => section.toJson()).toList()),
      },
      files: [http.MultipartFile.fromBytes('file', bytes, filename: filename)],
    );
    final data = _readJson(response);
    if (response.statusCode == 201) return MockExam.fromJson(data);
    throw Exception(_responseMessage(data, 'تعذر رفع الاختبار التجريبي'));
  }

  Future<List<MockExam>> fetchStudentMockExams() async {
    final response = await _get(
      Uri.parse('$kApiBaseUrl/api/student/mock-exams/'),
    );
    if (response.statusCode != 200) {
      throw Exception(_responseMessage(
          _readJson(response), 'تعذر تحميل الاختبارات المتاحة'));
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List)
      throw const FormatException('قائمة الاختبارات غير صالحة');
    return data
        .map(
            (item) => MockExam.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  Future<Map<String, dynamic>> startStudentMockExam(int examId) async {
    final response = await http.post(
      Uri.parse('$kApiBaseUrl/api/student/mock-exams/$examId/start/'),
      headers: _headers,
    );
    final data = _readJson(response);
    if (response.statusCode == 201) return data;
    throw Exception(_responseMessage(data, 'تعذر بدء الاختبار'));
  }

  Future<Map<String, dynamic>> submitStudentMockExam(
    int attemptId,
    Map<int, String> answers,
  ) async {
    final response = await http.post(
      Uri.parse(
          '$kApiBaseUrl/api/student/mock-exams/attempts/$attemptId/submit/'),
      headers: _headers,
      body: jsonEncode({
        'answers': answers.entries
            .map((entry) => {'question_id': entry.key, 'answer': entry.value})
            .toList(),
      }),
    );
    final data = _readJson(response);
    if (response.statusCode == 200) return data;
    throw Exception(_responseMessage(data, 'تعذر تسليم الاختبار'));
  }

  Future<List<Map<String, dynamic>>> fetchTeacherSections() async {
    final data = await fetchTeacherAcademicOptions();
    final sections = data['sections'];
    if (sections is! List) return const [];
    return sections
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  Future<List<GeneralAnnouncement>> fetchTeacherAnnouncements() async {
    final response = await _get(
      Uri.parse('$kApiBaseUrl/api/teacher/announcements/'),
    );
    if (response.statusCode != 200) {
      throw Exception(
          _responseMessage(_readJson(response), 'تعذر تحميل الرسائل'));
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List) throw const FormatException('قائمة الرسائل غير صالحة');
    return data
        .map((item) => GeneralAnnouncement.fromJson(
            Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  Future<GeneralAnnouncement> createTeacherAnnouncement({
    required String message,
    required List<SectionTarget> targetSections,
    required List<http.MultipartFile> attachments,
  }) async {
    final response = await _multipartPost(
      Uri.parse('$kApiBaseUrl/api/teacher/announcements/'),
      fields: {
        'message': message,
        'target_sections': jsonEncode(
            targetSections.map((section) => section.toJson()).toList()),
      },
      files: attachments,
    );
    final data = _readJson(response);
    if (response.statusCode == 201) return GeneralAnnouncement.fromJson(data);
    throw Exception(_responseMessage(data, 'تعذر إرسال الرسالة العامة'));
  }

  Future<List<GeneralAnnouncement>> fetchStudentAnnouncements() async {
    final response = await _get(
      Uri.parse('$kApiBaseUrl/api/student/announcements/'),
    );
    if (response.statusCode != 200) {
      throw Exception(
          _responseMessage(_readJson(response), 'تعذر تحميل الرسائل العامة'));
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List) throw const FormatException('قائمة الرسائل غير صالحة');
    return data
        .map((item) => GeneralAnnouncement.fromJson(
            Map<String, dynamic>.from(item as Map)))
        .toList();
  }

  Future<Uint8List> downloadAnnouncementAttachment(
    int announcementId,
    int attachmentId,
  ) async {
    final response = await _get(
      Uri.parse(
          '$kApiBaseUrl/api/student/announcements/$announcementId/attachments/$attachmentId/download/'),
    );
    if (response.statusCode == 200) return response.bodyBytes;
    throw Exception(_responseMessage(_readJson(response), 'تعذر تنزيل المرفق'));
  }

  Future<http.Response> _multipartPost(
    Uri uri, {
    required Map<String, String> fields,
    required List<http.MultipartFile> files,
  }) async {
    final request = http.MultipartRequest('POST', uri)
      ..fields.addAll(fields)
      ..files.addAll(files);
    if (token != null && token!.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.headers['Accept'] = 'application/json';
    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);
    if (response.statusCode == 401) {
      await logout();
    }
    return response;
  }

  Future<Map<String, dynamic>> requestLectureChange(
      Map<String, dynamic> payload) async {
    final res = await http.post(
      Uri.parse('$kApiBaseUrl/api/teacher/lecture-change/'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode == 201) return Map<String, dynamic>.from(data);
    throw Exception(data['message'] ?? 'تعذر إرسال الطلب');
  }

  Future<Map<String, dynamic>> uploadMaterial(
      Map<String, dynamic> payload) async {
    final res = await http.post(
      Uri.parse('$kApiBaseUrl/api/teacher/materials/'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    final data = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode == 201) return Map<String, dynamic>.from(data);
    throw Exception(data['message'] ?? 'تعذر رفع المحضر');
  }
}
