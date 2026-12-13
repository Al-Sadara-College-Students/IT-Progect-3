import json
import tempfile
from datetime import date, time
from io import BytesIO, StringIO
from unittest.mock import patch

from docx import Document
from django.core.management import call_command
from django.core.files.uploadedfile import SimpleUploadedFile
from django.db.utils import OperationalError
from rest_framework.test import APITestCase
from django.utils import timezone
from datetime import timedelta
from rest_framework_simplejwt.tokens import RefreshToken
from .models import (
    AttendanceSession,
    Course,
    CourseMaterial,
    CurriculumItem,
    CurriculumProgress,
    Fee,
    Grade,
    Lecture,
    SessionAttendance,
    Student,
    Teacher,
    User,
)
from .question_parser import MockQuestionType, parse_questions


class StudentRegistrationTests(APITestCase):
    def test_health_check_reports_database_connection(self):
        response = self.client.get('/api/health/')

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, {'status': 'ok', 'database': 'connected'})

    def test_health_check_does_not_hide_database_connection_errors(self):
        with patch(
            'portal.views.connection.ensure_connection',
            side_effect=OperationalError('database unavailable'),
        ):
            with self.assertRaises(OperationalError):
                self.client.get('/api/health/')

    def test_registration_login_and_dashboard(self):
        registration = self.client.post(
            '/api/auth/register/',
            {
                'email': 'new.student@example.com',
                'password': 'student-password',
                'full_name': 'طالب جديد',
                'major': 'تقنية المعلومات',
            },
            format='json',
        )

        self.assertEqual(registration.status_code, 201)
        self.assertIn('token', registration.data)
        self.assertEqual(registration.data['student']['email'], 'new.student@example.com')

        login = self.client.post(
            '/api/auth/login/',
            {'email': 'new.student@example.com', 'password': 'student-password'},
            format='json',
        )
        self.assertEqual(login.status_code, 200)

        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {login.data['token']}")
        dashboard = self.client.get('/api/student/bundle/')
        self.assertEqual(dashboard.status_code, 200)
        self.assertEqual(dashboard.data['student']['email'], 'new.student@example.com')

    def test_invalid_registration_data_returns_a_validation_error(self):
        response = self.client.post(
            '/api/auth/register/',
            {
                'email': 'not-an-email',
                'password': 'short',
                'full_name': 'طالب',
                'birth_date': 'not-a-date',
            },
            format='json',
        )

        self.assertEqual(response.status_code, 400)
        self.assertIn('errors', response.data)

    def test_demo_teacher_login_and_dashboard(self):
        login = self.client.post(
            '/api/auth/login/',
            {'email': 'teacher@university.edu', 'password': 'Teacher123!', 'role': 'teacher'},
            format='json',
        )
        self.assertEqual(login.status_code, 200)
        self.assertEqual(login.data['role'], 'teacher')
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {login.data['token']}")
        dashboard = self.client.get('/api/teacher/bundle/')
        self.assertEqual(dashboard.status_code, 200)
        self.assertIn('lectures', dashboard.data)
        self.assertIn('attendance_sessions', dashboard.data)


class AttendanceSessionTests(APITestCase):
    def setUp(self):
        teacher_login = self.client.post(
            '/api/auth/login/',
            {'email': 'teacher@university.edu', 'password': 'Teacher123!', 'role': 'teacher'},
            format='json',
        )
        self.teacher_token = teacher_login.data['token']
        student_login = self.client.post(
            '/api/auth/login/',
            {'email': 'student@university.edu', 'password': 'Student123!'},
            format='json',
        )
        self.student_token = student_login.data['token']
        self.lecture = Lecture.objects.filter(teacher__user__email='teacher@university.edu').first()

    def _create_session(self):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.teacher_token}')
        return self.client.post(
            '/api/teacher/attendance/sessions/',
            {'lecture_id': self.lecture.id, 'validity_seconds': 120},
            format='json',
        )

    def _scan(self, session_data, token=None):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.student_token}')
        return self.client.post(
            '/api/student/attendance/scan/',
            {
                'session_id': session_data['session']['id'],
                'token': token or session_data['token'],
            },
            format='json',
        )

    def test_student_can_scan_once_and_duplicate_scan_is_rejected(self):
        created = self._create_session()
        self.assertEqual(created.status_code, 201)
        self.assertIn('qr_payload', created.data)

        first_scan = self._scan(created.data)
        self.assertEqual(first_scan.status_code, 201)
        self.assertEqual(first_scan.data['attendance']['status'], SessionAttendance.Status.PRESENT)

        duplicate_scan = self._scan(created.data)
        self.assertEqual(duplicate_scan.status_code, 409)
        self.assertEqual(SessionAttendance.objects.filter(session_id=created.data['session']['id']).count(), 1)

    def test_expired_or_closed_session_cannot_be_scanned(self):
        created = self._create_session()
        session = AttendanceSession.objects.get(pk=created.data['session']['id'])
        session.expires_at = timezone.now() - timedelta(seconds=1)
        session.save(update_fields=['expires_at'])
        self.assertEqual(self._scan(created.data).status_code, 410)

        session.expires_at = timezone.now() + timedelta(minutes=2)
        session.save(update_fields=['expires_at'])
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.teacher_token}')
        self.assertEqual(
            self.client.post(f"/api/teacher/attendance/sessions/{session.id}/close/").status_code,
            200,
        )
        self.assertEqual(self._scan(created.data).status_code, 409)
        self.assertEqual(
            session.records.get(student__user__email='student@university.edu').status,
            SessionAttendance.Status.ABSENT,
        )
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.student_token}')
        dashboard = self.client.get('/api/student/bundle/')
        self.assertTrue(dashboard.data['overview']['attendance_warning'])
        self.assertEqual(dashboard.data['attendance'][0]['status'], SessionAttendance.Status.ABSENT)

    def test_token_rotation_invalidates_the_previous_qr(self):
        created = self._create_session()
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.teacher_token}')
        renewed = self.client.post(
            f"/api/teacher/attendance/sessions/{created.data['session']['id']}/renew/",
            {'validity_seconds': 120},
            format='json',
        )
        self.assertEqual(renewed.status_code, 200)
        self.assertEqual(self._scan(created.data).status_code, 403)
        self.assertEqual(self._scan(renewed.data).status_code, 201)

    def test_student_without_course_enrollment_is_rejected(self):
        created = self._create_session()
        user = User.objects.create_user(email='not-enrolled@example.com', password='student-password')
        student = Student.objects.create(
            user=user,
            student_number='2026999',
            full_name='طالب غير مسجل',
            major='تقنية المعلومات',
            department=self.lecture.department,
            academic_level=self.lecture.academic_level,
        )
        self.client.credentials(
            HTTP_AUTHORIZATION=f'Bearer {RefreshToken.for_user(student.user).access_token}',
        )
        response = self.client.post(
            '/api/student/attendance/scan/',
            {'session_id': created.data['session']['id'], 'token': created.data['token']},
            format='json',
        )
        self.assertEqual(response.status_code, 403)
        self.assertEqual(SessionAttendance.objects.filter(session_id=created.data['session']['id']).count(), 0)

    def test_teacher_can_edit_attendance_and_export_csv(self):
        created = self._create_session()
        scanned = self._scan(created.data)
        record_id = scanned.data['attendance']['id']
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {self.teacher_token}')
        updated = self.client.patch(
            f"/api/teacher/attendance/sessions/{created.data['session']['id']}/records/{record_id}/",
            {'status': SessionAttendance.Status.LATE},
            format='json',
        )
        self.assertEqual(updated.status_code, 200)
        self.assertEqual(updated.data['status'], SessionAttendance.Status.LATE)

        report = self.client.get('/api/teacher/attendance/export/')
        self.assertEqual(report.status_code, 200)
        self.assertIn('text/csv', report['Content-Type'])
        self.assertIn('متأخر'.encode(), report.content)


class AcademicFeatureTests(APITestCase):
    section = {'department': 'تقنية المعلومات', 'academic_level': 'المستوى الأول'}

    def setUp(self):
        self.teacher_user = User.objects.create_user(
            email='academic.teacher@example.com',
            password='teacher-password',
            role='teacher',
        )
        self.teacher = Teacher.objects.create(
            user=self.teacher_user,
            employee_number='ACADEMIC-T1001',
            full_name='أستاذ الاختبار',
            department=self.section['department'],
        )
        self.student_user = User.objects.create_user(
            email='academic.student@example.com',
            password='student-password',
            role='student',
        )
        self.student = Student.objects.create(
            user=self.student_user,
            student_number='ACADEMIC-1001',
            full_name='طالب الاختبار',
            major='تقنية المعلومات',
            department=self.section['department'],
            academic_level=self.section['academic_level'],
        )
        self.course = Course.objects.create(
            course_code='ACADEMIC-101',
            course_name='مقرر تجريبي',
        )
        self.lecture = Lecture.objects.create(
            teacher=self.teacher,
            course=self.course,
            department=self.section['department'],
            academic_level=self.section['academic_level'],
            lecture_date=date.today(),
            start_time=time(9),
            end_time=time(10),
        )
        self.teacher_token = str(RefreshToken.for_user(self.teacher_user).access_token)
        self.student_token = str(RefreshToken.for_user(self.student_user).access_token)

    def _authenticate(self, token):
        self.client.credentials(HTTP_AUTHORIZATION=f'Bearer {token}')

    def _approve_curriculum(self):
        return CurriculumItem.objects.create(
            teacher=self.teacher,
            course=self.course,
            department=self.section['department'],
            academic_level=self.section['academic_level'],
            lecture_title='المحاضرة الأولى',
            chapter_title='الفصل الأول',
            chapter_number=1,
            status=CurriculumItem.Status.STUDIED,
        )

    def _docx_upload(self):
        document = Document()
        document.add_paragraph('1. ما الخيار الصحيح؟')
        document.add_paragraph('A) خيار أول')
        document.add_paragraph('B) خيار ثان')
        document.add_paragraph('Answer: B')
        document.add_paragraph('2. العبارة التالية صحيحة؟')
        document.add_paragraph('Answer: خطأ')
        stream = BytesIO()
        document.save(stream)
        return SimpleUploadedFile(
            'practice.docx',
            stream.getvalue(),
            content_type='application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        )

    def test_parser_extracts_mcq_and_normalized_true_false_answers(self):
        questions = parse_questions(
            '1. اختر الصحيح\nA) خيار أ\nB) خيار ب\nالإجابة: ب\n'
            '2. العبارة صحيحة\nالإجابة: خطأ\n'
            '3. العبارة التالية صحيحة؟\nA) صح\nB) خطأ\nالإجابة: B'
        )

        self.assertEqual(questions[0]['question_type'], MockQuestionType.MULTIPLE_CHOICE)
        self.assertEqual(questions[0]['correct_answer'], 'B')
        self.assertEqual(questions[1]['question_type'], MockQuestionType.TRUE_FALSE)
        self.assertEqual(questions[1]['correct_answer'], 'FALSE')
        self.assertEqual(questions[2]['question_type'], MockQuestionType.TRUE_FALSE)
        self.assertEqual(questions[2]['correct_answer'], 'FALSE')

    def test_studied_curriculum_item_cannot_be_unlocked(self):
        item = CurriculumItem.objects.create(
            teacher=self.teacher,
            course=self.course,
            department=self.section['department'],
            academic_level=self.section['academic_level'],
            lecture_title='المحاضرة الأولى',
            chapter_title='الفصل الأول',
            summary='مراجعة أساسيات المنهج',
            page_start=8,
            page_end=30,
            progress_page=18,
            status=CurriculumItem.Status.IN_PROGRESS,
        )
        self._authenticate(self.teacher_token)
        out_of_range = self.client.patch(
            f'/api/teacher/curriculum/{item.id}/',
            {'current_page': 31},
            format='json',
        )
        self.assertEqual(out_of_range.status_code, 400)

        progress = self.client.patch(
            f'/api/teacher/curriculum/{item.id}/',
            {'current_page': 18, 'lecture_id': self.lecture.id},
            format='json',
        )
        self.assertEqual(progress.status_code, 200, progress.data)
        self.assertEqual(progress.data['progress_page'], 18)
        self.assertFalse(progress.data['is_locked'])
        self.assertEqual(len(progress.data['history']), 1)
        self.lecture.refresh_from_db()
        self.assertTrue(self.lecture.is_taught)
        self.assertFalse(self.lecture.is_completed)
        history_record = CurriculumProgress.objects.get(curriculum_item=item)
        self.assertEqual(history_record.teacher, self.teacher)
        self.assertEqual(history_record.course, self.course)
        self.assertEqual(history_record.department, self.section['department'])

        rewind = self.client.patch(
            f'/api/teacher/curriculum/{item.id}/',
            {'current_page': 17},
            format='json',
        )
        self.assertEqual(rewind.status_code, 409)

        completed = self.client.patch(
            f'/api/teacher/curriculum/{item.id}/',
            {'current_page': 30},
            format='json',
        )
        self.assertEqual(completed.status_code, 200, completed.data)
        self.assertTrue(completed.data['is_locked'])
        self.assertEqual(completed.data['status'], CurriculumItem.Status.STUDIED)
        self.assertEqual(len(completed.data['history']), 2)
        self.assertEqual(completed.data['course_progress_percentage'], 100)
        self.lecture.refresh_from_db()
        self.assertTrue(self.lecture.is_completed)

        session = AttendanceSession.objects.create(
            lecture=self.lecture,
            token_hash='a' * 64,
            expires_at=timezone.now(),
            is_open=False,
        )
        SessionAttendance.objects.create(
            session=session,
            student=self.student,
            status=SessionAttendance.Status.PRESENT,
        )
        teacher_bundle = self.client.get('/api/teacher/bundle/')
        lecture_data = next(
            lecture for lecture in teacher_bundle.data['lectures']
            if lecture['id'] == self.lecture.id
        )
        self.assertEqual(lecture_data['lesson_status'], 'منهاة')
        self.assertEqual(len(lecture_data['curriculum_items']), 1)
        self.assertEqual(
            lecture_data['curriculum_items'][0]['summary'],
            'مراجعة أساسيات المنهج',
        )
        self.assertEqual(lecture_data['attendance_summary']['total'], 1)
        self.assertEqual(lecture_data['attendance_summary']['present'], 1)

        locked_update = self.client.patch(
            f'/api/teacher/curriculum/{item.id}/',
            {'current_page': 29},
            format='json',
        )
        self.assertEqual(locked_update.status_code, 409)
        item.refresh_from_db()
        self.assertTrue(item.is_locked)
        self.assertEqual(item.status, CurriculumItem.Status.STUDIED)

        self._authenticate(self.teacher_token)
        curriculum = self.client.get('/api/teacher/curriculum/')
        self.assertEqual(curriculum.status_code, 200)
        self.assertEqual(curriculum.data['courses'][0]['progress_percentage'], 100)
        self.assertEqual(len(curriculum.data['items'][0]['history']), 2)
        self.assertTrue(all(
            not entry.get('is_demo', False)
            for entry in curriculum.data['items'][0]['history']
        ))

        self.assertEqual(
            self.client.post('/api/teacher/curriculum/', {}, format='json').status_code,
            405,
        )

        Grade.objects.create(student=self.student, course=self.course)
        self._authenticate(self.student_token)
        student_bundle = self.client.get('/api/student/bundle/')
        self.assertEqual(student_bundle.status_code, 200)
        self.assertEqual(student_bundle.data['curriculum'][0]['progress_page'], 30)

    def test_empty_academic_data_returns_explicit_demo_fallbacks(self):
        self._authenticate(self.student_token)
        bundle = self.client.get('/api/student/bundle/')
        self.assertEqual(bundle.status_code, 200)
        self.assertTrue(bundle.data['is_demo'])
        self.assertEqual(
            set(bundle.data['demo_sections']),
            {'النتائج', 'الرسوم', 'تقدم المنهج'},
        )
        self.assertTrue(bundle.data['grades'][0]['is_demo'])
        self.assertTrue(bundle.data['fees'][0]['is_demo'])

        record = self.client.get('/api/student/academic-record/')
        self.assertTrue(record.data['is_demo'])
        self.assertTrue(record.data['terms'][0]['courses'][0]['is_demo'])

        exams = self.client.get('/api/student/mock-exams/')
        self.assertTrue(exams.data[0]['is_demo'])

        self._authenticate(self.teacher_token)
        curriculum = self.client.get('/api/teacher/curriculum/')
        self.assertEqual(curriculum.status_code, 200)
        self.assertEqual(curriculum.data, {
            'is_demo': False,
            'courses': [{
                'id': self.course.id,
                'course_name': self.course.course_name,
                'course_code': self.course.course_code,
                'progress_percentage': 0,
                'sections': [self.section],
            }],
            'items': [],
        })
        options = self.client.get('/api/teacher/academic-options/')
        self.assertTrue(options.data['is_demo'])
        teacher_exams = self.client.get('/api/teacher/mock-exams/')
        self.assertTrue(teacher_exams.data[0]['is_demo'])

    def test_demo_curriculum_is_deduplicated_by_course(self):
        Grade.objects.create(
            student=self.student,
            course=self.course,
            academic_year='السنة الثانية',
            academic_year_order=2,
            semester='الفصل الأول',
            semester_order=1,
        )
        self._authenticate(self.student_token)

        bundle = self.client.get('/api/student/bundle/')

        self.assertEqual(bundle.status_code, 200)
        self.assertEqual(len(bundle.data['curriculum']), 1)
        self.assertTrue(bundle.data['curriculum'][0]['is_demo'])

    def test_empty_curriculum_history_is_shown_as_non_persistent_demo(self):
        CurriculumItem.objects.create(
            teacher=self.teacher,
            course=self.course,
            department=self.section['department'],
            academic_level=self.section['academic_level'],
            lecture_title='المحاضرة الأولى',
            chapter_title='الفصل الأول',
            chapter_number=1,
            page_start=8,
            page_end=30,
        )
        self._authenticate(self.teacher_token)

        response = self.client.get('/api/teacher/curriculum/')

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['items'][0]['history'], [])
        self.assertEqual(CurriculumProgress.objects.count(), 0)

    def test_academic_record_is_grouped_and_returns_weighted_averages(self):
        Grade.objects.create(
            student=self.student,
            course=self.course,
            academic_year='السنة الأولى',
            academic_year_order=1,
            academic_level='المستوى الأول',
            academic_level_order=1,
            semester='الفصل الأول',
            semester_order=1,
            grade=80,
            max_grade=100,
            status='ناجح',
        )
        Grade.objects.create(
            student=self.student,
            course=self.course,
            academic_year='السنة الأولى',
            academic_year_order=1,
            academic_level='المستوى الأول',
            academic_level_order=1,
            semester='الفصل الثاني',
            semester_order=2,
            grade=90,
            max_grade=100,
            status='ناجح',
        )

        self._authenticate(self.student_token)
        response = self.client.get('/api/student/academic-record/')

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            [term['semester'] for term in response.data['terms']],
            ['الفصل الأول', 'الفصل الثاني'],
        )
        self.assertEqual(response.data['terms'][0]['semester_average'], 80)
        self.assertEqual(response.data['terms'][1]['cumulative_average'], 85)
        self.assertEqual(
            response.data['terms'][0]['courses'][0]['academic_year'],
            'السنة الأولى',
        )
        self._authenticate(self.teacher_token)
        self.assertEqual(
            self.client.get('/api/student/academic-record/').status_code,
            403,
        )

    def test_academic_record_filters_by_term_and_course(self):
        second_course = Course.objects.create(
            course_code='ACADEMIC-102',
            course_name='مقرر ثان',
        )
        Grade.objects.create(
            student=self.student,
            course=self.course,
            academic_year='السنة الأولى',
            academic_year_order=1,
            academic_level='المستوى الأول',
            academic_level_order=1,
            semester='الفصل الأول',
            semester_order=1,
            grade=75,
        )
        Grade.objects.create(
            student=self.student,
            course=second_course,
            academic_year='السنة الأولى',
            academic_year_order=1,
            academic_level='المستوى الأول',
            academic_level_order=1,
            semester='الفصل الأول',
            semester_order=1,
            grade=90,
        )

        self._authenticate(self.student_token)
        response = self.client.get(
            '/api/student/academic-record/',
            {
                'academic_year': 'السنة الأولى',
                'academic_level': 'المستوى الأول',
                'semester': 'الفصل الأول',
                'course_id': self.course.id,
            },
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(response.data['terms']), 1)
        term = response.data['terms'][0]
        self.assertEqual(term['semester_average'], 82.5)
        self.assertEqual(len(term['courses']), 1)
        self.assertEqual(term['courses'][0]['course_id'], self.course.id)
        self.assertEqual(term['courses'][0]['grade'], '75.00')

    def test_student_bundle_exposes_fee_totals_and_payment_percentage(self):
        Fee.objects.create(
            student=self.student,
            description='رسوم الفصل',
            amount=1000,
            paid_amount=250,
        )

        self._authenticate(self.student_token)
        response = self.client.get('/api/student/bundle/')

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data['overview']['total_fees'], 1000)
        self.assertEqual(response.data['overview']['paid_fees'], 250)
        self.assertEqual(response.data['overview']['remaining_fees'], 750)
        self.assertEqual(response.data['overview']['payment_percentage'], 25)
        self.assertEqual(str(response.data['fees'][0]['remaining_amount']), '750.00')
        self.assertEqual(response.data['fees'][0]['payment_percentage'], 25)

    def test_student_receives_questions_without_answers_and_can_submit(self):
        Grade.objects.create(student=self.student, course=self.course)
        self._approve_curriculum()
        CourseMaterial.objects.create(
            teacher=self.teacher,
            course=self.course,
            department=self.section['department'],
            academic_level=self.section['academic_level'],
            title='ملزمة المقرر',
            file_name='notes.pdf',
            file_type='pdf',
            file_base64='encoded-content',
        )
        self._authenticate(self.teacher_token)
        upload = self.client.post(
            '/api/teacher/mock-exams/',
            {
                'course_id': str(self.course.id),
                'chapter_start': '1',
                'chapter_end': '1',
                'description': 'اختبار تجريبي للفصل الأول',
                'target_sections': json.dumps([self.section]),
                'file': self._docx_upload(),
            },
            format='multipart',
        )

        self.assertEqual(upload.status_code, 201, upload.data)
        self.assertEqual(upload.data['question_count'], 2)
        self.assertEqual(upload.data['chapter_start'], 1)
        self.assertEqual(upload.data['chapter_end'], 1)
        self.assertNotIn('file', upload.data)

        self._authenticate(self.student_token)
        exams = self.client.get('/api/student/mock-exams/')
        self.assertEqual(exams.status_code, 200)
        started = self.client.post(
            f"/api/student/mock-exams/{upload.data['id']}/start/",
        )
        self.assertEqual(started.status_code, 201)
        questions = started.data['questions']
        self.assertEqual(len(questions), 2)
        self.assertTrue(all('correct_answer' not in question for question in questions))

        submitted = self.client.post(
            f"/api/student/mock-exams/attempts/{started.data['attempt']['id']}/submit/",
            {
                'answers': [
                    {'question_id': questions[0]['id'], 'answer': 'B'},
                    {'question_id': questions[1]['id'], 'answer': 'FALSE'},
                ],
            },
            format='json',
        )
        self.assertEqual(submitted.status_code, 200, submitted.data)
        self.assertEqual(submitted.data['score'], 2)
        self.assertEqual(submitted.data['percentage'], 100)

    def test_exam_options_include_completed_curriculum_without_material_files(self):
        self._approve_curriculum()
        other_section = {
            'department': 'الأمن السيبراني',
            'academic_level': self.section['academic_level'],
        }
        Lecture.objects.create(
            teacher=self.teacher,
            course=self.course,
            department=other_section['department'],
            academic_level=other_section['academic_level'],
            lecture_date=date.today(),
            start_time=time(11),
            end_time=time(12),
        )
        CurriculumItem.objects.create(
            teacher=self.teacher,
            course=self.course,
            department=other_section['department'],
            academic_level=other_section['academic_level'],
            lecture_title='المحاضرة الثانية',
            chapter_title='الفصل الثاني',
            chapter_number=2,
            status=CurriculumItem.Status.STUDIED,
        )
        self._authenticate(self.teacher_token)
        response = self.client.get('/api/teacher/academic-options/')

        self.assertEqual(response.status_code, 200)
        course = response.data['exam_courses'][0]
        self.assertEqual(
            {
                (section['department'], section['academic_level'])
                for section in course['sections']
            },
            {
                (self.section['department'], self.section['academic_level']),
                (other_section['department'], other_section['academic_level']),
            },
        )

    def test_announcement_attachment_is_private_and_section_scoped(self):
        with tempfile.TemporaryDirectory() as media_dir, self.settings(MEDIA_ROOT=media_dir):
            self._authenticate(self.teacher_token)
            created = self.client.post(
                '/api/teacher/announcements/',
                {
                    'message': 'يرجى مراجعة المحاضرة المرفقة.',
                    'target_sections': json.dumps([self.section]),
                    'attachments': SimpleUploadedFile(
                        'lecture.pdf',
                        b'%PDF-private-content',
                        content_type='application/pdf',
                    ),
                },
                format='multipart',
            )
            self.assertEqual(created.status_code, 201, created.data)
            attachment = created.data['attachments'][0]
            self.assertNotIn('file', attachment)
            self.assertNotIn('url', attachment)

            self._authenticate(self.student_token)
            inbox = self.client.get('/api/student/announcements/')
            self.assertEqual(inbox.status_code, 200)
            self.assertEqual(len(inbox.data), 1)
            download = self.client.get(
                f"/api/student/announcements/{created.data['id']}/"
                f"attachments/{attachment['id']}/download/"
            )
            self.assertEqual(download.status_code, 200)
            self.assertEqual(b''.join(download.streaming_content), b'%PDF-private-content')

            other_user = User.objects.create_user(
                email='other.section@example.com',
                password='student-password',
                role='student',
            )
            Student.objects.create(
                user=other_user,
                student_number='ACADEMIC-1002',
                full_name='طالب من قسم آخر',
                major='تقنية المعلومات',
                department='قسم مختلف',
                academic_level=self.section['academic_level'],
            )
            self._authenticate(
                str(RefreshToken.for_user(other_user).access_token),
            )
            self.assertEqual(self.client.get('/api/student/announcements/').data, [])
            forbidden_download = self.client.get(
                f"/api/student/announcements/{created.data['id']}/"
                f"attachments/{attachment['id']}/download/"
            )
            self.assertEqual(forbidden_download.status_code, 404)


class SeedDemoDataCommandTests(APITestCase):
    def test_seed_command_is_repeatable_and_populates_student_workflows(self):
        with tempfile.TemporaryDirectory() as media_dir, self.settings(
            MEDIA_ROOT=media_dir,
            DEBUG=True,
        ):
            call_command('seed_demo_data', stdout=StringIO())
            call_command('seed_demo_data', stdout=StringIO())

            teacher_login = self.client.post(
                '/api/auth/login/',
                {
                    'email': 'seed.teacher@example.test',
                    'password': 'DemoPass2026!',
                    'role': 'teacher',
                },
                format='json',
            )
            self.assertEqual(teacher_login.status_code, 200, teacher_login.data)
            self.client.credentials(
                HTTP_AUTHORIZATION=f"Bearer {teacher_login.data['token']}",
            )
            options = self.client.get('/api/teacher/academic-options/')
            self.assertEqual(options.status_code, 200)
            self.assertFalse(options.data['is_demo'])
            self.assertEqual(
                [chapter['number'] for chapter in options.data['exam_courses'][0]['chapters']],
                [1, 2],
            )

            student_login = self.client.post(
                '/api/auth/login/',
                {
                    'email': 'seed.student.one@example.test',
                    'password': 'DemoPass2026!',
                },
                format='json',
            )
            self.assertEqual(student_login.status_code, 200, student_login.data)
            self.client.credentials(
                HTTP_AUTHORIZATION=f"Bearer {student_login.data['token']}",
            )

            bundle = self.client.get('/api/student/bundle/')
            self.assertEqual(bundle.status_code, 200)
            self.assertEqual(len(bundle.data['payments']), 2)
            self.assertTrue(bundle.data['payments'][0]['payment_date'])
            self.assertTrue(any(
                row.get('recorded_at') or row.get('attendance_time')
                for row in bundle.data['attendance']
            ))

            exams = self.client.get('/api/student/mock-exams/')
            self.assertEqual(exams.status_code, 200)
            real_exam = next(exam for exam in exams.data if not exam['is_demo'])
            started = self.client.post(
                f"/api/student/mock-exams/{real_exam['id']}/start/",
            )
            self.assertEqual(started.status_code, 201, started.data)
            self.assertTrue(all(
                'correct_answer' not in question
                for question in started.data['questions']
            ))

            announcements = self.client.get('/api/student/announcements/')
            self.assertEqual(announcements.status_code, 200)
            self.assertEqual(len(announcements.data), 1)
            attachment = announcements.data[0]['attachments'][0]
            download = self.client.get(
                f"/api/student/announcements/{announcements.data[0]['id']}/"
                f"attachments/{attachment['id']}/download/",
            )
            self.assertEqual(download.status_code, 200)
            self.assertTrue(
                b''.join(download.streaming_content).startswith(b'%PDF-1.4'),
            )

            teacher = Teacher.objects.get(user__email='seed.teacher@example.test')
            self.assertEqual(teacher.lectures.count(), 3)
            self.assertEqual(teacher.curriculum_items.count(), 3)
            self.assertEqual(teacher.curriculum_progress.count(), 5)
            self.assertEqual(teacher.mock_exams.count(), 1)
            self.assertEqual(teacher.announcements.count(), 1)
            self.assertEqual(
                Student.objects.filter(user__email__startswith='seed.student.').count(),
                2,
            )
