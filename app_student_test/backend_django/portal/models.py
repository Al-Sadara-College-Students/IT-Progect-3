from django.db import models
from django.db.models import Q
from django.contrib.auth.models import AbstractBaseUser, BaseUserManager, PermissionsMixin
from django.core.exceptions import ValidationError
from django.utils import timezone


class UserManager(BaseUserManager):
    def create_user(self, email, password=None, role='student', **extra_fields):
        if not email:
            raise ValueError('البريد الإلكتروني مطلوب')
        email = self.normalize_email(email)
        user = self.model(email=email, role=role, **extra_fields)
        user.set_password(password)
        user.save(using=self._db)
        return user

    def create_superuser(self, email, password=None, **extra_fields):
        extra_fields.setdefault('is_staff', True)
        extra_fields.setdefault('is_superuser', True)
        return self.create_user(email, password, role='admin', **extra_fields)


class User(AbstractBaseUser, PermissionsMixin):
    email = models.EmailField(unique=True)
    role = models.CharField(max_length=32, default='student')
    is_active = models.BooleanField(default=True)
    is_staff = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    objects = UserManager()
    USERNAME_FIELD = 'email'

    class Meta:
        db_table = 'auth_user_custom'


class Student(models.Model):
    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name='student_profile')
    student_number = models.CharField(max_length=32, unique=True)
    full_name = models.CharField(max_length=150)
    national_id = models.CharField(max_length=50, unique=True, null=True, blank=True)
    birth_date = models.DateField(null=True, blank=True)
    gender = models.CharField(max_length=16, default='ذكر')
    phone = models.CharField(max_length=30, blank=True, default='')
    address = models.TextField(blank=True, default='')
    college = models.CharField(max_length=120, blank=True, default='')
    department = models.CharField(max_length=120, blank=True, default='')
    major = models.CharField(max_length=120)
    academic_level = models.CharField(max_length=50, default='المستوى الأول')
    profile_image_base64 = models.TextField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = 'students'


class Course(models.Model):
    course_code = models.CharField(max_length=32, unique=True)
    course_name = models.CharField(max_length=150)
    credit_hours = models.IntegerField(default=3)

    class Meta:
        db_table = 'courses'


class Grade(models.Model):
    student = models.ForeignKey(Student, on_delete=models.CASCADE, related_name='grades')
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name='grades')
    academic_year = models.CharField(max_length=40, default='غير محددة')
    academic_year_order = models.PositiveSmallIntegerField(default=0)
    academic_level = models.CharField(max_length=50, blank=True, default='')
    academic_level_order = models.PositiveSmallIntegerField(default=0)
    semester = models.CharField(max_length=50, default='الفصل الأول')
    semester_order = models.PositiveSmallIntegerField(default=1)
    assignments = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    attendance_score = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    practical = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    theoretical = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    participation = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    grade = models.DecimalField(max_digits=5, decimal_places=2, default=0)
    max_grade = models.DecimalField(max_digits=5, decimal_places=2, default=100)
    status = models.CharField(max_length=32, default='ناجح')

    class Meta:
        db_table = 'grades'
        ordering = [
            'academic_year_order',
            'academic_level_order',
            'semester_order',
            'course__course_name',
        ]
        constraints = [
            models.UniqueConstraint(
                fields=[
                    'student',
                    'course',
                    'academic_year',
                    'academic_level',
                    'semester',
                ],
                name='unique_grade_per_student_course_term',
            ),
        ]


class Fee(models.Model):
    student = models.ForeignKey(Student, on_delete=models.CASCADE, related_name='fees')
    description = models.CharField(max_length=200)
    amount = models.DecimalField(max_digits=12, decimal_places=2)
    paid_amount = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    due_date = models.DateField(null=True, blank=True)

    class Meta:
        db_table = 'fees'
        constraints = [
            models.CheckConstraint(
                condition=(
                    Q(amount__gte=0)
                    & Q(paid_amount__gte=0)
                    & Q(paid_amount__lte=models.F('amount'))
                ),
                name='fee_paid_amount_within_total',
            ),
        ]


class Payment(models.Model):
    student = models.ForeignKey(Student, on_delete=models.CASCADE, related_name='payments')
    fee = models.ForeignKey(Fee, on_delete=models.SET_NULL, null=True, blank=True, related_name='payments')
    title = models.CharField(max_length=200)
    amount = models.DecimalField(max_digits=12, decimal_places=2)
    payment_date = models.DateField()
    method = models.CharField(max_length=64, default='نقداً')

    class Meta:
        db_table = 'payments'


class Attendance(models.Model):
    student = models.ForeignKey(Student, on_delete=models.CASCADE, related_name='attendance_records')
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name='attendance_records')
    attendance_date = models.DateField()
    attendance_time = models.TimeField(null=True, blank=True)
    status = models.CharField(max_length=32, default='حاضر')

    class Meta:
        db_table = 'attendance'
        unique_together = ('student', 'course', 'attendance_date')


class Notification(models.Model):
    student = models.ForeignKey(Student, on_delete=models.CASCADE, null=True, blank=True, related_name='notifications')
    title = models.CharField(max_length=200)
    body = models.TextField()
    created_date = models.DateField(auto_now_add=True)
    is_read = models.BooleanField(default=False)

    class Meta:
        db_table = 'notifications'


class Teacher(models.Model):
    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name='teacher_profile')
    employee_number = models.CharField(max_length=32, unique=True)
    full_name = models.CharField(max_length=150)
    college = models.CharField(max_length=120, blank=True, default='')
    department = models.CharField(max_length=120, blank=True, default='')
    phone = models.CharField(max_length=30, blank=True, default='')
    profile_image_base64 = models.TextField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = 'teachers'


class Lecture(models.Model):
    teacher = models.ForeignKey(Teacher, on_delete=models.CASCADE, related_name='lectures')
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name='lectures')
    department = models.CharField(max_length=120)
    academic_level = models.CharField(max_length=50, default='المستوى الأول')
    lecture_date = models.DateField()
    start_time = models.TimeField()
    end_time = models.TimeField()
    hall = models.CharField(max_length=100, blank=True, default='')
    status = models.CharField(max_length=32, default='مجدولة')
    is_taught = models.BooleanField(default=False)
    is_completed = models.BooleanField(default=False)

    class Meta:
        db_table = 'lectures'
        ordering = ['lecture_date', 'start_time']


class AttendanceSession(models.Model):
    lecture = models.ForeignKey(Lecture, on_delete=models.CASCADE, related_name='attendance_sessions')
    token_hash = models.CharField(max_length=64)
    expires_at = models.DateTimeField()
    is_open = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    closed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        db_table = 'attendance_sessions'
        ordering = ['-created_at']
        constraints = [
            models.UniqueConstraint(
                fields=['lecture'],
                condition=Q(is_open=True),
                name='one_open_attendance_session_per_lecture',
            ),
        ]


class SessionAttendance(models.Model):
    class Status(models.TextChoices):
        PRESENT = 'حاضر', 'حاضر'
        LATE = 'متأخر', 'متأخر'
        ABSENT = 'غائب', 'غائب'
        EXCUSED = 'بعذر', 'بعذر'

    session = models.ForeignKey(AttendanceSession, on_delete=models.CASCADE, related_name='records')
    student = models.ForeignKey(Student, on_delete=models.CASCADE, related_name='session_attendance_records')
    status = models.CharField(max_length=16, choices=Status.choices, default=Status.PRESENT)
    recorded_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = 'session_attendance'
        ordering = ['recorded_at']
        constraints = [
            models.UniqueConstraint(
                fields=['session', 'student'],
                name='unique_student_attendance_per_session',
            ),
        ]


class LectureChangeRequest(models.Model):
    lecture = models.ForeignKey(Lecture, on_delete=models.CASCADE, related_name='change_requests')
    teacher = models.ForeignKey(Teacher, on_delete=models.CASCADE, related_name='change_requests')
    request_type = models.CharField(max_length=32, default='تأجيل')
    requested_date = models.DateField(null=True, blank=True)
    requested_time = models.TimeField(null=True, blank=True)
    reason = models.TextField(blank=True, default='')
    status = models.CharField(max_length=32, default='قيد المراجعة')
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = 'lecture_change_requests'
        ordering = ['-created_at']


class CourseMaterial(models.Model):
    teacher = models.ForeignKey(Teacher, on_delete=models.CASCADE, related_name='materials')
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name='materials')
    department = models.CharField(max_length=120)
    academic_level = models.CharField(max_length=50, default='المستوى الأول')
    title = models.CharField(max_length=200)
    file_name = models.CharField(max_length=255)
    file_type = models.CharField(max_length=20, default='pdf')
    file_base64 = models.TextField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = 'course_materials'
        ordering = ['-created_at']


class AcademicProgress(models.Model):
    teacher = models.ForeignKey(Teacher, on_delete=models.CASCADE, related_name='progress_records')
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name='progress_records')
    department = models.CharField(max_length=120)
    academic_level = models.CharField(max_length=50)
    completed_percentage = models.PositiveSmallIntegerField(default=0)
    last_topic = models.CharField(max_length=200, blank=True, default='')
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = 'academic_progress'
        unique_together = ('teacher', 'course', 'department', 'academic_level')


class CurriculumItem(models.Model):
    class Status(models.TextChoices):
        STUDIED = 'تم الدراسة', 'تم الدراسة'
        IN_PROGRESS = 'جاري الدراسة', 'جاري الدراسة'
        POSTPONED = 'يتم التأجيل', 'يتم التأجيل'

    teacher = models.ForeignKey(Teacher, on_delete=models.CASCADE, related_name='curriculum_items')
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name='curriculum_items')
    lecture = models.ForeignKey(
        Lecture,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='curriculum_items',
    )
    department = models.CharField(max_length=120)
    academic_level = models.CharField(max_length=50)
    lecture_title = models.CharField(max_length=200)
    chapter_title = models.CharField(max_length=200)
    summary = models.TextField(blank=True, default='')
    chapter_number = models.PositiveSmallIntegerField(null=True, blank=True)
    page_start = models.PositiveIntegerField(null=True, blank=True)
    page_end = models.PositiveIntegerField(null=True, blank=True)
    progress_page = models.PositiveIntegerField(null=True, blank=True)
    status = models.CharField(max_length=32, choices=Status.choices, default=Status.IN_PROGRESS)
    is_locked = models.BooleanField(default=False)
    locked_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        db_table = 'curriculum_items'
        ordering = ['course__course_name', 'lecture_title', 'chapter_title', 'page_start', 'id']
        indexes = [
            models.Index(fields=['teacher', 'course', 'department', 'academic_level']),
        ]

    def save(self, *args, **kwargs):
        if (
            self.page_start is not None
            and self.page_end is not None
            and self.page_end < self.page_start
        ):
            raise ValidationError('يجب أن تكون صفحة النهاية بعد صفحة البداية.')
        if self.progress_page is not None and (
            self.page_start is None
            or self.page_end is None
            or not self.page_start <= self.progress_page <= self.page_end
        ):
            raise ValidationError('صفحة التقدم يجب أن تكون ضمن نطاق الفصل المحدد.')
        if self.pk:
            previous = type(self).objects.only(
                'status',
                'is_locked',
                'progress_page',
            ).get(pk=self.pk)
            if previous.is_locked and (
                self.status != self.Status.STUDIED
                or not self.is_locked
                or (
                    previous.progress_page is not None
                    and self.progress_page != previous.progress_page
                )
            ):
                raise ValidationError('لا يمكن التراجع عن فصل تم اعتماده.')
        if self.is_locked and self.status != self.Status.STUDIED:
            raise ValidationError('العنصر المقفل يجب أن يبقى بحالة تم الدراسة.')
        if self.status == self.Status.STUDIED:
            if self.page_end is not None:
                if self.progress_page is None:
                    self.progress_page = self.page_end
                elif self.progress_page != self.page_end:
                    raise ValidationError('لا يمكن اعتماد الفصل قبل الوصول إلى آخر صفحة.')
            self.is_locked = True
            self.locked_at = self.locked_at or timezone.now()
        super().save(*args, **kwargs)


class CurriculumProgress(models.Model):
    curriculum_item = models.ForeignKey(
        CurriculumItem,
        on_delete=models.CASCADE,
        related_name='progress_history',
    )
    teacher = models.ForeignKey(
        Teacher,
        on_delete=models.CASCADE,
        related_name='curriculum_progress',
    )
    course = models.ForeignKey(
        Course,
        on_delete=models.CASCADE,
        related_name='curriculum_progress',
    )
    department = models.CharField(max_length=120)
    academic_level = models.CharField(max_length=50)
    current_page = models.PositiveIntegerField()
    progress_percentage = models.DecimalField(max_digits=5, decimal_places=2)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = 'curriculum_progress'
        ordering = ['created_at', 'id']
        indexes = [
            models.Index(
                fields=['teacher', 'course', 'department', 'academic_level', 'created_at'],
            ),
        ]
        constraints = [
            models.CheckConstraint(
                condition=Q(progress_percentage__gte=0) & Q(progress_percentage__lte=100),
                name='curriculum_progress_percentage_range',
            ),
        ]


class MockExam(models.Model):
    teacher = models.ForeignKey(Teacher, on_delete=models.CASCADE, related_name='mock_exams')
    course = models.ForeignKey(Course, on_delete=models.CASCADE, related_name='mock_exams')
    description = models.CharField(max_length=500)
    chapter_start = models.PositiveSmallIntegerField(null=True, blank=True)
    chapter_end = models.PositiveSmallIntegerField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    is_published = models.BooleanField(default=True)

    class Meta:
        db_table = 'mock_exams'
        ordering = ['-created_at']


class MockExamTarget(models.Model):
    exam = models.ForeignKey(MockExam, on_delete=models.CASCADE, related_name='targets')
    department = models.CharField(max_length=120)
    academic_level = models.CharField(max_length=50)

    class Meta:
        db_table = 'mock_exam_targets'
        constraints = [
            models.UniqueConstraint(
                fields=['exam', 'department', 'academic_level'],
                name='unique_mock_exam_section',
            ),
        ]


class MockExamQuestion(models.Model):
    class QuestionType(models.TextChoices):
        MULTIPLE_CHOICE = 'mcq', 'اختيار من متعدد'
        TRUE_FALSE = 'true_false', 'صح أو خطأ'

    exam = models.ForeignKey(MockExam, on_delete=models.CASCADE, related_name='questions')
    position = models.PositiveSmallIntegerField()
    question_type = models.CharField(max_length=16, choices=QuestionType.choices)
    question_text = models.TextField()
    options = models.JSONField(default=list)
    correct_answer = models.CharField(max_length=32)

    class Meta:
        db_table = 'mock_exam_questions'
        ordering = ['position']
        constraints = [
            models.UniqueConstraint(
                fields=['exam', 'position'],
                name='unique_mock_exam_question_position',
            ),
        ]


class MockExamAttempt(models.Model):
    exam = models.ForeignKey(MockExam, on_delete=models.CASCADE, related_name='attempts')
    student = models.ForeignKey(Student, on_delete=models.CASCADE, related_name='mock_exam_attempts')
    started_at = models.DateTimeField(auto_now_add=True)
    submitted_at = models.DateTimeField(null=True, blank=True)
    score = models.PositiveSmallIntegerField(null=True, blank=True)
    question_count = models.PositiveSmallIntegerField()

    class Meta:
        db_table = 'mock_exam_attempts'
        ordering = ['-started_at']


class MockExamAnswer(models.Model):
    attempt = models.ForeignKey(MockExamAttempt, on_delete=models.CASCADE, related_name='answers')
    question = models.ForeignKey(MockExamQuestion, on_delete=models.CASCADE, related_name='attempt_answers')
    answer = models.CharField(max_length=32, blank=True, default='')
    is_correct = models.BooleanField(default=False)

    class Meta:
        db_table = 'mock_exam_answers'
        constraints = [
            models.UniqueConstraint(
                fields=['attempt', 'question'],
                name='unique_answer_per_attempt_question',
            ),
        ]


class GeneralAnnouncement(models.Model):
    teacher = models.ForeignKey(Teacher, on_delete=models.CASCADE, related_name='announcements')
    message = models.TextField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = 'general_announcements'
        ordering = ['-created_at']


class AnnouncementTarget(models.Model):
    announcement = models.ForeignKey(
        GeneralAnnouncement,
        on_delete=models.CASCADE,
        related_name='targets',
    )
    department = models.CharField(max_length=120)
    academic_level = models.CharField(max_length=50)

    class Meta:
        db_table = 'announcement_targets'
        constraints = [
            models.UniqueConstraint(
                fields=['announcement', 'department', 'academic_level'],
                name='unique_announcement_section',
            ),
        ]


class AnnouncementAttachment(models.Model):
    announcement = models.ForeignKey(
        GeneralAnnouncement,
        on_delete=models.CASCADE,
        related_name='attachments',
    )
    file = models.FileField(upload_to='private/announcements/%Y/%m/')
    original_name = models.CharField(max_length=255)
    content_type = models.CharField(max_length=100, blank=True, default='')
    file_size = models.PositiveBigIntegerField()
    uploaded_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = 'announcement_attachments'


