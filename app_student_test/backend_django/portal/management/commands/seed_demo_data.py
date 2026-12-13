import hashlib
from datetime import date, time, timedelta
from decimal import Decimal

from django.conf import settings
from django.core.files.base import ContentFile
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from django.utils import timezone

from portal.models import (
    AnnouncementAttachment,
    AnnouncementTarget,
    Attendance,
    AttendanceSession,
    Course,
    CurriculumItem,
    CurriculumProgress,
    Fee,
    GeneralAnnouncement,
    Grade,
    Lecture,
    MockExam,
    MockExamQuestion,
    MockExamTarget,
    Payment,
    SessionAttendance,
    Student,
    Teacher,
    User,
)


SEED_PASSWORD = 'DemoPass2026!'
SEED_DEPARTMENT = 'تقنية المعلومات'
SEED_LEVEL = 'المستوى الأول'


def _reference_pdf():
    text = b'Demo course reference document - seeded local data.'
    stream = b'BT /F1 14 Tf 50 740 Td (' + text + b') Tj ET\n'
    objects = [
        b'<< /Type /Catalog /Pages 2 0 R >>',
        b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        (
            b'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] '
            b'/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>'
        ),
        b'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
        b'<< /Length '
        + str(len(stream)).encode('ascii')
        + b' >>\nstream\n'
        + stream
        + b'endstream',
    ]
    output = bytearray(b'%PDF-1.4\n')
    offsets = [0]
    for index, obj in enumerate(objects, start=1):
        offsets.append(len(output))
        output.extend(f'{index} 0 obj\n'.encode('ascii'))
        output.extend(obj)
        output.extend(b'\nendobj\n')

    xref_offset = len(output)
    output.extend(f'xref\n0 {len(offsets)}\n'.encode('ascii'))
    output.extend(b'0000000000 65535 f \n')
    for offset in offsets[1:]:
        output.extend(f'{offset:010d} 00000 n \n'.encode('ascii'))
    output.extend(
        f'trailer\n<< /Size {len(offsets)} /Root 1 0 R >>\n'
        f'startxref\n{xref_offset}\n%%EOF\n'.encode('ascii')
    )
    return bytes(output)


class Command(BaseCommand):
    help = 'Create repeatable local demonstration data for portal workflows.'

    def add_arguments(self, parser):
        parser.add_argument(
            '--password',
            default=SEED_PASSWORD,
            help='Password assigned to the seeded demo accounts.',
        )
        parser.add_argument(
            '--allow-production',
            action='store_true',
            help='Allow seeded demo accounts in non-debug environments.',
        )

    def handle(self, *args, **options):
        if not settings.DEBUG and not options['allow_production']:
            raise CommandError(
                'Refusing to seed a non-debug database. Use --allow-production '
                'only when you intentionally want demo accounts and sample records.'
            )
        password = options['password']
        if not password or len(password) < 12:
            raise CommandError('The demo password must be at least 12 characters.')

        with transaction.atomic():
            teacher_user = self._user(
                'seed.teacher@example.test',
                'teacher',
                password,
            )
            teacher, _ = Teacher.objects.update_or_create(
                user=teacher_user,
                defaults={
                    'employee_number': 'SEED-T-0001',
                    'full_name': 'أستاذ العرض التجريبي',
                    'college': 'كلية الحوسبة',
                    'department': SEED_DEPARTMENT,
                    'phone': '0000000000',
                },
            )
            students = []
            for suffix, student_number, name in (
                ('one', 'SEED-S-0001', 'طالب العرض الأول'),
                ('two', 'SEED-S-0002', 'طالب العرض الثاني'),
            ):
                user = self._user(
                    f'seed.student.{suffix}@example.test',
                    'student',
                    password,
                )
                student, _ = Student.objects.update_or_create(
                    user=user,
                    defaults={
                        'student_number': student_number,
                        'full_name': name,
                        'national_id': f'SEED-NID-{suffix.upper()}',
                        'phone': '0000000000',
                        'college': 'كلية الحوسبة',
                        'department': SEED_DEPARTMENT,
                        'major': 'تقنية المعلومات',
                        'academic_level': SEED_LEVEL,
                    },
                )
                students.append(student)

            course, _ = Course.objects.update_or_create(
                course_code='SEED-CS101',
                defaults={
                    'course_name': 'مدخل إلى البرمجة',
                    'credit_hours': 3,
                },
            )

            for index, student in enumerate(students):
                Grade.objects.update_or_create(
                    student=student,
                    course=course,
                    academic_year='2026-2027',
                    academic_level=SEED_LEVEL,
                    semester='الفصل الأول',
                    defaults={
                        'academic_year_order': 2026,
                        'academic_level_order': 1,
                        'semester_order': 1,
                        'assignments': Decimal('18.00'),
                        'attendance_score': Decimal('9.00'),
                        'practical': Decimal('17.00'),
                        'theoretical': Decimal('42.00') - Decimal(index * 3),
                        'participation': Decimal('5.00'),
                        'grade': Decimal('91.00') - Decimal(index * 3),
                        'max_grade': Decimal('100.00'),
                        'status': 'ناجح',
                    },
                )

            fees = []
            fee_specs = (
                (students[0], 'رسوم الفصل الأول', Decimal('1200.00'), Decimal('700.00')),
                (students[1], 'رسوم الفصل الأول', Decimal('900.00'), Decimal('350.00')),
            )
            for student, description, amount, paid_amount in fee_specs:
                fee, _ = Fee.objects.update_or_create(
                    student=student,
                    description=description,
                    defaults={
                        'amount': amount,
                        'paid_amount': paid_amount,
                        'due_date': date(2026, 12, 31),
                    },
                )
                fees.append(fee)

            payment_specs = (
                (students[0], fees[0], 'دفعة الرسوم الأولى', Decimal('400.00'), date(2026, 10, 15), 'تحويل بنكي'),
                (students[0], fees[0], 'دفعة الرسوم الثانية', Decimal('300.00'), date(2026, 11, 15), 'نقداً'),
                (students[1], fees[1], 'دفعة الرسوم', Decimal('350.00'), date(2026, 11, 20), 'تحويل بنكي'),
            )
            for student, fee, title, amount, payment_date, method in payment_specs:
                Payment.objects.update_or_create(
                    student=student,
                    title=title,
                    payment_date=payment_date,
                    defaults={
                        'fee': fee,
                        'amount': amount,
                        'method': method,
                    },
                )

            attendance_rows = (
                (
                    students[0],
                    date(2026, 11, 26),
                    time(9, 2),
                    SessionAttendance.Status.PRESENT,
                ),
                (
                    students[1],
                    date(2026, 11, 26),
                    time(9, 14),
                    SessionAttendance.Status.LATE,
                ),
            )
            for student, attendance_date, attendance_time, attendance_status in attendance_rows:
                Attendance.objects.update_or_create(
                    student=student,
                    course=course,
                    attendance_date=attendance_date,
                    defaults={
                        'attendance_time': attendance_time,
                        'status': attendance_status,
                    },
                )

            lecture_specs = (
                (
                    'قاعة العرض التجريبي 1',
                    date(2026, 10, 22),
                    time(9, 0),
                    time(10, 30),
                    'المحاضرة الأولى',
                    True,
                    True,
                ),
                (
                    'قاعة العرض التجريبي 2',
                    date(2026, 11, 5),
                    time(9, 0),
                    time(10, 30),
                    'المحاضرة الثانية',
                    True,
                    True,
                ),
                (
                    'قاعة العرض التجريبي 3',
                    date(2026, 12, 3),
                    time(9, 0),
                    time(10, 30),
                    'المحاضرة الثالثة',
                    True,
                    False,
                ),
            )
            lectures = []
            for hall, lecture_date, start_time, end_time, _title, is_taught, is_completed in lecture_specs:
                lecture, _ = Lecture.objects.update_or_create(
                    teacher=teacher,
                    course=course,
                    hall=hall,
                    defaults={
                        'department': SEED_DEPARTMENT,
                        'academic_level': SEED_LEVEL,
                        'lecture_date': lecture_date,
                        'start_time': start_time,
                        'end_time': end_time,
                        'status': 'منفذة' if is_completed else 'مجدولة',
                        'is_taught': is_taught,
                        'is_completed': is_completed,
                    },
                )
                lectures.append(lecture)

            chapter_specs = (
                (1, 'الفصل الأول', 8, 30, 30, CurriculumItem.Status.STUDIED, lectures[0]),
                (2, 'الفصل الثاني', 31, 54, 54, CurriculumItem.Status.STUDIED, lectures[1]),
                (3, 'الفصل الثالث', 55, 72, 62, CurriculumItem.Status.IN_PROGRESS, lectures[2]),
            )
            curriculum_items = []
            for number, chapter, page_start, page_end, progress_page, item_status, lecture in chapter_specs:
                item, _ = CurriculumItem.objects.get_or_create(
                    teacher=teacher,
                    course=course,
                    department=SEED_DEPARTMENT,
                    academic_level=SEED_LEVEL,
                    chapter_number=number,
                    defaults={
                        'lecture': lecture,
                        'lecture_title': f'شرح {chapter}',
                        'chapter_title': chapter,
                        'summary': f'ملاحظات دراسية منظمة حول {chapter}.',
                        'page_start': page_start,
                        'page_end': page_end,
                        'progress_page': progress_page,
                        'status': item_status,
                        'is_locked': item_status == CurriculumItem.Status.STUDIED,
                    },
                )
                curriculum_items.append(item)
                lecture.is_taught = True
                lecture.is_completed = item.is_locked
                lecture.save(update_fields=['is_taught', 'is_completed'])

            history_pages = (
                (curriculum_items[0], (15, 30)),
                (curriculum_items[1], (54,)),
                (curriculum_items[2], (60, 62)),
            )
            for item, pages in history_pages:
                page_count = item.page_end - item.page_start + 1
                for page in pages:
                    percentage = Decimal(
                        str(round((page - item.page_start + 1) * 100 / page_count, 2))
                    )
                    CurriculumProgress.objects.get_or_create(
                        curriculum_item=item,
                        current_page=page,
                        defaults={
                            'teacher': teacher,
                            'course': course,
                            'department': SEED_DEPARTMENT,
                            'academic_level': SEED_LEVEL,
                            'progress_percentage': percentage,
                        },
                    )

            now = timezone.now()
            session_token_hash = hashlib.sha256(
                f'seed-attendance:{lectures[2].pk}'.encode('utf-8')
            ).hexdigest()
            session, _ = AttendanceSession.objects.get_or_create(
                lecture=lectures[2],
                token_hash=session_token_hash,
                defaults={
                    'expires_at': now - timedelta(minutes=5),
                    'is_open': False,
                    'closed_at': now,
                },
            )
            for student, attendance_status in (
                (students[0], SessionAttendance.Status.PRESENT),
                (students[1], SessionAttendance.Status.LATE),
            ):
                SessionAttendance.objects.get_or_create(
                    session=session,
                    student=student,
                    defaults={'status': attendance_status},
                )

            exam, _ = MockExam.objects.get_or_create(
                teacher=teacher,
                course=course,
                description='اختبار تجريبي للفصلين الأول والثاني',
                defaults={
                    'chapter_start': 1,
                    'chapter_end': 2,
                    'is_published': True,
                },
            )
            MockExamTarget.objects.get_or_create(
                exam=exam,
                department=SEED_DEPARTMENT,
                academic_level=SEED_LEVEL,
            )
            questions = (
                {
                    'position': 1,
                    'question_type': 'mcq',
                    'question_text': 'أي بنية تستخدم لتخزين قيمة واحدة قابلة للتغيير؟',
                    'options': [
                        {'key': 'A', 'text': 'ثابت'},
                        {'key': 'B', 'text': 'متغير'},
                        {'key': 'C', 'text': 'تعليق'},
                        {'key': 'D', 'text': 'دالة فقط'},
                    ],
                    'correct_answer': 'B',
                },
                {
                    'position': 2,
                    'question_type': 'true_false',
                    'question_text': 'يمكن أن تتغير قيمة المتغير أثناء تنفيذ البرنامج.',
                    'options': [
                        {'key': 'TRUE', 'text': 'صح'},
                        {'key': 'FALSE', 'text': 'خطأ'},
                    ],
                    'correct_answer': 'TRUE',
                },
            )
            for question in questions:
                MockExamQuestion.objects.get_or_create(
                    exam=exam,
                    position=question['position'],
                    defaults=question,
                )

            announcement_message = (
                'تم إرفاق مرجع تجريبي للمحاضرتين الأولى والثانية. '
                'هذه بيانات Seed مخصصة للاختبار المحلي.'
            )
            announcement, _ = GeneralAnnouncement.objects.get_or_create(
                teacher=teacher,
                message=announcement_message,
            )
            AnnouncementTarget.objects.get_or_create(
                announcement=announcement,
                department=SEED_DEPARTMENT,
                academic_level=SEED_LEVEL,
            )
            self._ensure_attachment(announcement)

        self.stdout.write(self.style.SUCCESS('Demo portal data is ready.'))
        self.stdout.write('Teacher: seed.teacher@example.test')
        self.stdout.write(
            'Students: seed.student.one@example.test and '
            'seed.student.two@example.test'
        )
        self.stdout.write('All seeded accounts use the supplied --password value.')
        self.stdout.write(f'Course: {course.course_code} • {course.course_name}')
        self.stdout.write(
            'Seed data is isolated by SEED identifiers and rerunning this command '
            'does not delete unrelated records.'
        )

    @staticmethod
    def _user(email, role, password):
        user, _ = User.objects.get_or_create(
            email=email,
            defaults={'role': role},
        )
        user.role = role
        user.is_active = True
        user.set_password(password)
        user.save(update_fields=['role', 'is_active', 'password'])
        return user

    @staticmethod
    def _ensure_attachment(announcement):
        filename = 'seed-course-reference.pdf'
        attachment = AnnouncementAttachment.objects.filter(
            announcement=announcement,
            original_name=filename,
        ).first()
        if attachment is None:
            attachment = AnnouncementAttachment(
                announcement=announcement,
                original_name=filename,
                content_type='application/pdf',
                file_size=0,
            )
        if not attachment.file or not attachment.file.storage.exists(attachment.file.name):
            contents = _reference_pdf()
            attachment.file_size = len(contents)
            attachment.content_type = 'application/pdf'
            attachment.file.save(filename, ContentFile(contents), save=False)
            attachment.save()
