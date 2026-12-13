from rest_framework import serializers
from .models import (
    Student, Grade, Fee, Payment, Attendance, Notification,
    Teacher, Lecture, LectureChangeRequest, CourseMaterial,
    AttendanceSession, SessionAttendance, CurriculumItem, CurriculumProgress, MockExam,
    MockExamTarget, MockExamQuestion, MockExamAttempt, GeneralAnnouncement,
    AnnouncementTarget, AnnouncementAttachment
)


class StudentRegistrationSerializer(serializers.Serializer):
    email = serializers.EmailField()
    password = serializers.CharField(min_length=6, write_only=True, trim_whitespace=False)
    full_name = serializers.CharField(max_length=150)
    national_id = serializers.CharField(max_length=50, required=False, allow_blank=True)
    birth_date = serializers.DateField(required=False, allow_null=True)
    gender = serializers.CharField(max_length=16, required=False, default='ذكر')
    phone = serializers.CharField(max_length=30, required=False, allow_blank=True)
    address = serializers.CharField(required=False, allow_blank=True)
    college = serializers.CharField(max_length=120, required=False, allow_blank=True)
    department = serializers.CharField(max_length=120, required=False, allow_blank=True)
    major = serializers.CharField(max_length=120, required=False, default='تقنية المعلومات')
    academic_level = serializers.CharField(max_length=50, required=False, default='المستوى الأول')
    profile_image_base64 = serializers.CharField(required=False, allow_blank=True, allow_null=True)


class StudentSerializer(serializers.ModelSerializer):
    email = serializers.EmailField(source='user.email', read_only=True)

    class Meta:
        model = Student
        fields = [
            'id', 'student_number', 'full_name', 'email', 'national_id',
            'birth_date', 'gender', 'phone', 'address', 'college',
            'department', 'major', 'academic_level', 'profile_image_base64'
        ]


class GradeSerializer(serializers.ModelSerializer):
    course_name = serializers.CharField(source='course.course_name', read_only=True)
    course_code = serializers.CharField(source='course.course_code', read_only=True)
    course_id = serializers.IntegerField(source='course.id', read_only=True)
    course_credit_hours = serializers.IntegerField(
        source='course.credit_hours',
        read_only=True,
    )
    grade_percentage = serializers.SerializerMethodField()

    class Meta:
        model = Grade
        fields = [
            'id', 'course_id', 'course_name', 'course_code', 'course_credit_hours',
            'academic_year', 'academic_year_order', 'academic_level',
            'academic_level_order', 'semester', 'semester_order',
            'assignments', 'attendance_score', 'practical',
            'theoretical', 'participation', 'grade', 'max_grade',
            'grade_percentage', 'status',
        ]

    def get_grade_percentage(self, instance):
        if instance.max_grade <= 0:
            return 0
        return round(float(instance.grade / instance.max_grade * 100), 2)


class FeeSerializer(serializers.ModelSerializer):
    remaining_amount = serializers.SerializerMethodField()
    payment_percentage = serializers.SerializerMethodField()

    class Meta:
        model = Fee
        fields = [
            'id', 'description', 'amount', 'paid_amount',
            'remaining_amount', 'payment_percentage', 'due_date',
        ]

    def get_remaining_amount(self, instance):
        return instance.amount - instance.paid_amount

    def get_payment_percentage(self, instance):
        if instance.amount <= 0:
            return 0
        return round(float(instance.paid_amount / instance.amount * 100), 2)


class PaymentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Payment
        fields = ['id', 'title', 'amount', 'payment_date', 'method']


class AttendanceSerializer(serializers.ModelSerializer):
    course_name = serializers.CharField(source='course.course_name', read_only=True)
    course_id = serializers.IntegerField(source='course.id', read_only=True)

    class Meta:
        model = Attendance
        fields = [
            'id',
            'course_id',
            'course_name',
            'attendance_date',
            'attendance_time',
            'status',
        ]


class AttendanceSessionSerializer(serializers.ModelSerializer):
    lecture_id = serializers.IntegerField(read_only=True)
    course_id = serializers.IntegerField(source='lecture.course_id', read_only=True)
    course_name = serializers.CharField(source='lecture.course.course_name', read_only=True)
    course_code = serializers.CharField(source='lecture.course.course_code', read_only=True)
    department = serializers.CharField(source='lecture.department', read_only=True)
    academic_level = serializers.CharField(source='lecture.academic_level', read_only=True)
    lecture_date = serializers.DateField(source='lecture.lecture_date', read_only=True)
    attendance_count = serializers.IntegerField(read_only=True, default=0)

    class Meta:
        model = AttendanceSession
        fields = [
            'id', 'lecture_id', 'course_id', 'course_name', 'course_code',
            'department', 'academic_level', 'lecture_date', 'expires_at',
            'is_open', 'created_at', 'closed_at', 'attendance_count',
        ]


class SessionAttendanceSerializer(serializers.ModelSerializer):
    student_id = serializers.IntegerField(read_only=True)
    student_name = serializers.CharField(source='student.full_name', read_only=True)
    student_number = serializers.CharField(source='student.student_number', read_only=True)
    course_id = serializers.IntegerField(source='session.lecture.course_id', read_only=True)
    course_name = serializers.CharField(source='session.lecture.course.course_name', read_only=True)
    attendance_date = serializers.DateField(source='session.lecture.lecture_date', read_only=True)

    class Meta:
        model = SessionAttendance
        fields = [
            'id', 'session_id', 'student_id', 'student_name', 'student_number',
            'course_id', 'course_name', 'attendance_date', 'status', 'recorded_at',
        ]
        read_only_fields = fields


class AttendanceSessionCreateSerializer(serializers.Serializer):
    lecture_id = serializers.IntegerField()
    validity_seconds = serializers.IntegerField(min_value=30, max_value=3600, default=120)


class AttendanceSessionRenewSerializer(serializers.Serializer):
    validity_seconds = serializers.IntegerField(min_value=30, max_value=3600, default=120)


class AttendanceScanSerializer(serializers.Serializer):
    session_id = serializers.IntegerField()
    token = serializers.CharField(max_length=128, trim_whitespace=True)


class SessionAttendanceStatusSerializer(serializers.Serializer):
    status = serializers.ChoiceField(choices=SessionAttendance.Status.choices)


class NotificationSerializer(serializers.ModelSerializer):
    class Meta:
        model = Notification
        fields = ['id', 'title', 'body', 'created_date', 'is_read']


class TeacherSerializer(serializers.ModelSerializer):
    email = serializers.EmailField(source='user.email', read_only=True)

    class Meta:
        model = Teacher
        fields = [
            'id', 'employee_number', 'full_name', 'email', 'college',
            'department', 'phone', 'profile_image_base64'
        ]


class LectureCurriculumItemSerializer(serializers.ModelSerializer):
    class Meta:
        model = CurriculumItem
        fields = [
            'id', 'lecture_title', 'chapter_title', 'chapter_number',
            'page_start', 'page_end', 'progress_page', 'summary', 'is_locked',
        ]
        read_only_fields = fields


class LectureSerializer(serializers.ModelSerializer):
    course_name = serializers.CharField(source='course.course_name', read_only=True)
    course_code = serializers.CharField(source='course.course_code', read_only=True)
    course_id = serializers.IntegerField(source='course.id', read_only=True)
    curriculum_items = LectureCurriculumItemSerializer(many=True, read_only=True)
    lesson_status = serializers.SerializerMethodField()
    attendance_summary = serializers.SerializerMethodField()

    class Meta:
        model = Lecture
        fields = [
            'id', 'course_id', 'course_name', 'course_code', 'department', 'academic_level',
            'lecture_date', 'start_time', 'end_time', 'hall', 'status', 'is_taught',
            'is_completed', 'lesson_status', 'curriculum_items', 'attendance_summary',
        ]

    def get_lesson_status(self, instance):
        if instance.is_completed:
            return 'منهاة'
        if instance.is_taught:
            return 'تم تدريسها'
        return 'غير منتهية'

    def get_attendance_summary(self, instance):
        session = next(iter(instance.attendance_sessions.all()), None)
        if session is None:
            return {
                'session_id': None,
                'is_open': False,
                'total': 0,
                'present': 0,
                'late': 0,
                'absent': 0,
                'excused': 0,
            }

        counts = {}
        for record in session.records.all():
            counts[record.status] = counts.get(record.status, 0) + 1
        return {
            'session_id': session.id,
            'is_open': session.is_open,
            'total': sum(counts.values()),
            'present': counts.get(SessionAttendance.Status.PRESENT, 0),
            'late': counts.get(SessionAttendance.Status.LATE, 0),
            'absent': counts.get(SessionAttendance.Status.ABSENT, 0),
            'excused': counts.get(SessionAttendance.Status.EXCUSED, 0),
        }


class LectureChangeSerializer(serializers.ModelSerializer):
    course_name = serializers.CharField(source='lecture.course.course_name', read_only=True)

    class Meta:
        model = LectureChangeRequest
        fields = [
            'id', 'lecture', 'course_name', 'request_type', 'requested_date',
            'requested_time', 'reason', 'status', 'created_at'
        ]
        read_only_fields = ['status', 'created_at']


class CourseMaterialSerializer(serializers.ModelSerializer):
    course_name = serializers.CharField(source='course.course_name', read_only=True)
    course_code = serializers.CharField(source='course.course_code', read_only=True)

    class Meta:
        model = CourseMaterial
        fields = [
            'id', 'course_name', 'course_code', 'department', 'academic_level',
            'title', 'file_name', 'file_type', 'file_base64', 'created_at'
        ]


class CurriculumItemSerializer(serializers.ModelSerializer):
    course_name = serializers.CharField(source='course.course_name', read_only=True)
    course_code = serializers.CharField(source='course.course_code', read_only=True)

    class Meta:
        model = CurriculumItem
        fields = [
            'id', 'course', 'course_name', 'course_code', 'lecture', 'department',
            'academic_level', 'lecture_title', 'chapter_title', 'summary', 'chapter_number', 'page_start',
            'page_end', 'progress_page', 'status', 'is_locked', 'locked_at', 'created_at',
            'updated_at',
        ]
        read_only_fields = fields


class CurriculumProgressSerializer(serializers.Serializer):
    current_page = serializers.IntegerField(min_value=1)
    lecture_id = serializers.IntegerField(min_value=1, required=False)


class CurriculumProgressHistorySerializer(serializers.ModelSerializer):
    class Meta:
        model = CurriculumProgress
        fields = ['id', 'current_page', 'progress_percentage', 'created_at']
        read_only_fields = fields


class TeacherCurriculumItemSerializer(serializers.ModelSerializer):
    course_name = serializers.CharField(source='course.course_name', read_only=True)
    course_code = serializers.CharField(source='course.course_code', read_only=True)
    history = CurriculumProgressHistorySerializer(
        source='progress_history',
        many=True,
        read_only=True,
    )
    course_progress_percentage = serializers.SerializerMethodField()

    class Meta:
        model = CurriculumItem
        fields = [
            'id', 'course', 'course_name', 'course_code', 'lecture', 'department',
            'academic_level', 'lecture_title', 'chapter_title', 'summary', 'chapter_number',
            'page_start', 'page_end', 'progress_page', 'status', 'is_locked',
            'locked_at', 'created_at', 'updated_at', 'history',
            'course_progress_percentage',
        ]
        read_only_fields = fields

    def get_course_progress_percentage(self, instance):
        return self.context.get('course_progress_by_id', {}).get(instance.course_id, 0)


class SectionTargetSerializer(serializers.Serializer):
    department = serializers.CharField(max_length=120)
    academic_level = serializers.CharField(max_length=50)


class MockExamUploadSerializer(serializers.Serializer):
    course_id = serializers.IntegerField(min_value=1)
    chapter_start = serializers.IntegerField(min_value=1)
    chapter_end = serializers.IntegerField(min_value=1)
    description = serializers.CharField(max_length=500, allow_blank=False)
    target_sections = SectionTargetSerializer(many=True, allow_empty=False, max_length=100)
    file = serializers.FileField(write_only=True)

    def validate(self, attrs):
        if attrs['chapter_start'] > attrs['chapter_end']:
            raise serializers.ValidationError({
                'chapter_end': 'يجب أن يكون الفصل الأخير مساوياً أو بعد الفصل الأول.',
            })
        return attrs

    def validate_file(self, value):
        extension = value.name.rsplit('.', 1)[-1].lower() if '.' in value.name else ''
        if extension not in ('pdf', 'docx'):
            raise serializers.ValidationError('يُسمح بملف PDF أو DOCX فقط.')
        if value.size > 10 * 1024 * 1024:
            raise serializers.ValidationError('الحد الأقصى لحجم الملف 10 ميغابايت.')
        return value

    def validate_target_sections(self, value):
        keys = [(item['department'].strip().casefold(), item['academic_level'].strip().casefold())
                for item in value]
        if len(set(keys)) != len(keys):
            raise serializers.ValidationError('القسم والمستوى مكرران.')
        return value


class MockExamTeacherSerializer(serializers.ModelSerializer):
    course_name = serializers.CharField(source='course.course_name', read_only=True)
    course_code = serializers.CharField(source='course.course_code', read_only=True)
    question_count = serializers.IntegerField(source='questions.count', read_only=True)
    target_sections = SectionTargetSerializer(source='targets.all', many=True, read_only=True)
    is_demo = serializers.SerializerMethodField()

    class Meta:
        model = MockExam
        fields = [
            'id', 'course_name', 'course_code', 'chapter_start', 'chapter_end', 'description',
            'question_count', 'target_sections', 'created_at', 'is_published',
            'is_demo',
        ]

    def get_is_demo(self, _instance):
        return False


class MockExamStudentSerializer(serializers.ModelSerializer):
    course_name = serializers.CharField(source='course.course_name', read_only=True)
    course_code = serializers.CharField(source='course.course_code', read_only=True)
    question_count = serializers.IntegerField(source='questions.count', read_only=True)
    is_demo = serializers.SerializerMethodField()

    class Meta:
        model = MockExam
        fields = [
            'id', 'course_name', 'course_code', 'chapter_start', 'chapter_end',
            'description', 'question_count', 'created_at', 'is_demo',
        ]

    def get_is_demo(self, _instance):
        return False


class MockExamQuestionStudentSerializer(serializers.ModelSerializer):
    class Meta:
        model = MockExamQuestion
        fields = ['id', 'position', 'question_type', 'question_text', 'options']


class MockExamAnswerInputSerializer(serializers.Serializer):
    question_id = serializers.IntegerField(min_value=1)
    answer = serializers.CharField(max_length=32, allow_blank=True)


class MockExamSubmitSerializer(serializers.Serializer):
    answers = MockExamAnswerInputSerializer(many=True, max_length=200)

    def validate_answers(self, value):
        question_ids = [item['question_id'] for item in value]
        if len(set(question_ids)) != len(question_ids):
            raise serializers.ValidationError('لا تكرر إجابة السؤال.')
        return value


class MockExamAttemptSerializer(serializers.ModelSerializer):
    class Meta:
        model = MockExamAttempt
        fields = ['id', 'exam_id', 'started_at', 'submitted_at', 'score', 'question_count']
        read_only_fields = fields


class AnnouncementCreateSerializer(serializers.Serializer):
    message = serializers.CharField(max_length=5000, allow_blank=False)
    target_sections = SectionTargetSerializer(many=True, allow_empty=False, max_length=100)
    attachments = serializers.ListField(
        child=serializers.FileField(),
        required=False,
        allow_empty=True,
        max_length=5,
    )

    def validate_target_sections(self, value):
        keys = [(item['department'].strip().casefold(), item['academic_level'].strip().casefold())
                for item in value]
        if len(set(keys)) != len(keys):
            raise serializers.ValidationError('القسم والمستوى مكرران.')
        return value

    def validate_attachments(self, value):
        allowed = {'pdf', 'doc', 'docx', 'ppt', 'pptx', 'png', 'jpg', 'jpeg'}
        for file in value:
            extension = file.name.rsplit('.', 1)[-1].lower() if '.' in file.name else ''
            if extension not in allowed:
                raise serializers.ValidationError('المرفق يجب أن يكون مستنداً أو صورة بصيغة مدعومة.')
            if file.size > 10 * 1024 * 1024:
                raise serializers.ValidationError(f'حجم الملف {file.name} أكبر من 10 ميغابايت.')
        return value


class AnnouncementAttachmentSerializer(serializers.ModelSerializer):
    class Meta:
        model = AnnouncementAttachment
        fields = ['id', 'original_name', 'content_type', 'file_size']
        read_only_fields = fields


class GeneralAnnouncementSerializer(serializers.ModelSerializer):
    teacher_name = serializers.CharField(source='teacher.full_name', read_only=True)
    targets = SectionTargetSerializer(source='targets.all', many=True, read_only=True)
    attachments = AnnouncementAttachmentSerializer(source='attachments.all', many=True, read_only=True)

    class Meta:
        model = GeneralAnnouncement
        fields = ['id', 'teacher_name', 'message', 'created_at', 'targets', 'attachments']
        read_only_fields = fields
