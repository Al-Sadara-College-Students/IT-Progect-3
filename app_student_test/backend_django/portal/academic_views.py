import json
import mimetypes
import os

from django.db import transaction
from django.db.models import Q
from django.http import FileResponse
from django.utils import timezone
from rest_framework import status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from .models import (
    AnnouncementAttachment,
    AnnouncementTarget,
    Course,
    CurriculumItem,
    CurriculumProgress,
    GeneralAnnouncement,
    Grade,
    Lecture,
    MockExam,
    MockExamAnswer,
    MockExamAttempt,
    MockExamQuestion,
    MockExamTarget,
    Notification,
    Student,
)
from .question_parser import QuestionDocumentError, extract_questions
from .demo_data import (
    demo_mock_exam,
    demo_teacher_academic_options,
)
from .serializers import (
    AnnouncementCreateSerializer,
    CurriculumItemSerializer,
    CurriculumProgressSerializer,
    TeacherCurriculumItemSerializer,
    GeneralAnnouncementSerializer,
    MockExamAttemptSerializer,
    MockExamQuestionStudentSerializer,
    MockExamStudentSerializer,
    MockExamSubmitSerializer,
    MockExamTeacherSerializer,
    MockExamUploadSerializer,
    SectionTargetSerializer,
)


def _teacher_for(request):
    if request.user.role != 'teacher' or not hasattr(request.user, 'teacher_profile'):
        return None
    return request.user.teacher_profile


def _student_for(request):
    if request.user.role != 'student' or not hasattr(request.user, 'student_profile'):
        return None
    return request.user.student_profile


def _teacher_sections(teacher):
    return list(
        Lecture.objects.filter(teacher=teacher)
        .values('department', 'academic_level')
        .distinct()
        .order_by('department', 'academic_level')
    )


def _section_is_taught(teacher, course_id, department, academic_level):
    return Lecture.objects.filter(
        teacher=teacher,
        course_id=course_id,
        department__iexact=department.strip(),
        academic_level__iexact=academic_level.strip(),
    ).exists()


def _parse_sections(raw):
    if not isinstance(raw, str):
        return raw
    try:
        return json.loads(raw)
    except json.JSONDecodeError:
        return None


def _request_data(request, *, file_key=None, attachments=False):
    payload = {
        key: request.data.get(key)
        for key in ('course_id', 'chapter_start', 'chapter_end', 'description', 'message')
        if key in request.data
    }
    payload['target_sections'] = _parse_sections(request.data.get('target_sections'))
    if file_key:
        payload['file'] = request.FILES.get(file_key)
    if attachments:
        payload['attachments'] = request.FILES.getlist('attachments')
    return payload


def _valid_teacher_targets(teacher, sections):
    return all(
        any(
            item['department'].strip().casefold() == section['department'].strip().casefold()
            and item['academic_level'].strip().casefold()
            == section['academic_level'].strip().casefold()
            for item in _teacher_sections(teacher)
        )
        for section in sections
    )


def _student_section_filter(sections):
    query = Q()
    for section in sections:
        query |= Q(
            department__iexact=section['department'].strip(),
            academic_level__iexact=section['academic_level'].strip(),
        )
    return query


def _eligible_exam_students(course, sections):
    return Student.objects.filter(
        grades__course=course,
    ).filter(_student_section_filter(sections)).distinct()


def _student_exam_queryset(student):
    return MockExam.objects.filter(
        is_published=True,
        course__grades__student=student,
        targets__department__iexact=student.department,
        targets__academic_level__iexact=student.academic_level,
    ).select_related('course').distinct()


def _course_progress_percentage(items):
    total_pages = 0
    covered_pages = 0
    for item in items:
        if item.page_start is None or item.page_end is None:
            continue
        page_count = item.page_end - item.page_start + 1
        if page_count <= 0:
            continue
        total_pages += page_count
        if item.progress_page is not None:
            covered_pages += min(
                page_count,
                max(0, item.progress_page - item.page_start + 1),
            )
    if not total_pages:
        return 0
    return round(covered_pages * 100 / total_pages, 2)


def _student_exam_or_none(student, exam_id):
    return _student_exam_queryset(student).filter(pk=exam_id).first()


def _question_payload(exam):
    return MockExamQuestionStudentSerializer(
        exam.questions.all(),
        many=True,
    ).data


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def teacher_curriculum(request):
    teacher = _teacher_for(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)

    course_id = request.query_params.get('course_id')
    if course_id:
        try:
            course_id = int(course_id)
        except ValueError:
            return Response({'message': 'معرّف المقرر غير صالح'}, status=status.HTTP_400_BAD_REQUEST)

    assignments = list(
        Lecture.objects.filter(teacher=teacher)
        .select_related('course')
        .order_by()
        .values(
            'course_id',
            'course__course_name',
            'course__course_code',
            'department',
            'academic_level',
        )
        .distinct()
    )
    if course_id is not None:
        assignments = [
            assignment
            for assignment in assignments
            if assignment['course_id'] == course_id
        ]
    taught_sections = {
        (
            assignment['course_id'],
            assignment['department'].strip().casefold(),
            assignment['academic_level'].strip().casefold(),
        )
        for assignment in assignments
    }
    all_items = [
        item
        for item in CurriculumItem.objects.filter(teacher=teacher)
        .select_related('course', 'lecture')
        .prefetch_related('progress_history')
        if (
            item.course_id,
            item.department.strip().casefold(),
            item.academic_level.strip().casefold(),
        ) in taught_sections
    ]
    progress_by_course = {}
    for item in all_items:
        progress_by_course.setdefault(item.course_id, []).append(item)
    progress_percentages = {
        course_id: _course_progress_percentage(course_items)
        for course_id, course_items in progress_by_course.items()
    }
    item_data = TeacherCurriculumItemSerializer(
        all_items,
        many=True,
        context={'course_progress_by_id': progress_percentages},
    ).data
    courses_by_id = {}
    for assignment in assignments:
        course = courses_by_id.setdefault(
            assignment['course_id'],
            {
                'id': assignment['course_id'],
                'course_name': assignment['course__course_name'],
                'course_code': assignment['course__course_code'],
                'progress_percentage': progress_percentages.get(
                    assignment['course_id'],
                    0,
                ),
                'sections': [],
            },
        )
        section = {
            'department': assignment['department'],
            'academic_level': assignment['academic_level'],
        }
        if section not in course['sections']:
            course['sections'].append(section)

    return Response({
        'is_demo': False,
        'courses': list(courses_by_id.values()),
        'items': item_data,
    })


@api_view(['PATCH'])
@permission_classes([IsAuthenticated])
def update_curriculum_item(request, item_id):
    teacher = _teacher_for(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)
    serializer = CurriculumProgressSerializer(data=request.data)
    if not serializer.is_valid():
        return Response(
            {'message': 'صفحة التقدم غير صالحة', 'errors': serializer.errors},
            status=status.HTTP_400_BAD_REQUEST,
        )
    with transaction.atomic():
        item = CurriculumItem.objects.select_for_update().filter(
            pk=item_id,
            teacher=teacher,
        ).select_related('course').first()
        if item is None:
            return Response({'message': 'عنصر المنهج غير موجود'}, status=status.HTTP_404_NOT_FOUND)
        if item.is_locked:
            return Response(
                {'message': 'هذا الفصل معتمد ومقفل ولا يمكن تغيير تقدمه.'},
                status=status.HTTP_409_CONFLICT,
            )
        if item.page_start is None or item.page_end is None:
            return Response(
                {'message': 'لا يمكن رفع التقدم قبل إعداد نطاق صفحات الفصل من الإدارة.'},
                status=status.HTTP_409_CONFLICT,
            )
        current_page = serializer.validated_data['current_page']
        if not item.page_start <= current_page <= item.page_end:
            return Response(
                {'message': 'الصفحة المحددة يجب أن تكون ضمن نطاق الفصل.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if item.progress_page is not None and current_page < item.progress_page:
            return Response(
                {'message': 'لا يمكن إرجاع التقدم إلى صفحة أسبق من آخر صفحة محفوظة.'},
                status=status.HTTP_409_CONFLICT,
            )
        lecture_id = serializer.validated_data.get('lecture_id')
        lecture = item.lecture
        if lecture_id is not None:
            lecture = Lecture.objects.filter(
                pk=lecture_id,
                teacher=teacher,
                course_id=item.course_id,
                department__iexact=item.department,
                academic_level__iexact=item.academic_level,
            ).first()
            if lecture is None:
                return Response(
                    {'message': 'المحاضرة لا تطابق إسناد المقرر والقسم.'},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            if item.lecture_id is not None and item.lecture_id != lecture.id:
                return Response(
                    {'message': 'هذا الفصل مرتبط بمحاضرة أخرى مسبقاً.'},
                    status=status.HTTP_409_CONFLICT,
                )
            item.lecture = lecture
        item.progress_page = current_page
        item.status = (
            CurriculumItem.Status.STUDIED
            if current_page == item.page_end
            else CurriculumItem.Status.IN_PROGRESS
        )
        item.save()
        progress_percentage = round(
            (current_page - item.page_start + 1)
            * 100
            / (item.page_end - item.page_start + 1),
            2,
        )
        CurriculumProgress.objects.create(
            curriculum_item=item,
            teacher=teacher,
            course=item.course,
            department=item.department,
            academic_level=item.academic_level,
            current_page=current_page,
            progress_percentage=progress_percentage,
        )
        if lecture is not None:
            lecture.is_taught = True
            linked_items = CurriculumItem.objects.filter(lecture=lecture)
            lecture.is_completed = (
                linked_items.exists()
                and not linked_items.filter(is_locked=False).exists()
            )
            lecture.save(update_fields=['is_taught', 'is_completed'])
    item = CurriculumItem.objects.select_related('course', 'lecture').prefetch_related(
        'progress_history',
    ).get(pk=item.pk)
    course_items = list(
        CurriculumItem.objects.filter(teacher=teacher, course=item.course)
    )
    data = TeacherCurriculumItemSerializer(
        item,
        context={
            'course_progress_by_id': {
                item.course_id: _course_progress_percentage(course_items),
            },
        },
    ).data
    return Response(data)


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def teacher_academic_options(request):
    teacher = _teacher_for(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)

    sections = _teacher_sections(teacher)
    completed = CurriculumItem.objects.filter(
        teacher=teacher,
        status=CurriculumItem.Status.STUDIED,
        is_locked=True,
    )
    by_course = {}
    course_items = list(
        CurriculumItem.objects.filter(teacher=teacher).select_related('course')
    )
    course_progress = {}
    for course_item in course_items:
        course_progress.setdefault(course_item.course_id, []).append(course_item)

    for item in completed.select_related('course'):
        if not _section_is_taught(teacher, item.course_id, item.department, item.academic_level):
            continue
        by_course.setdefault(item.course_id, {
            'id': item.course_id,
            'course_name': item.course.course_name,
            'course_code': item.course.course_code,
            'sections': {},
            'chapters': {},
            'progress_percentage': _course_progress_percentage(
                course_progress.get(item.course_id, [])
            ),
            'is_demo': False,
        })
        key = (item.department, item.academic_level)
        by_course[item.course_id]['sections'][key] = {
            'department': item.department,
            'academic_level': item.academic_level,
        }
        if item.chapter_number is not None:
            by_course[item.course_id]['chapters'][item.chapter_number] = {
                'number': item.chapter_number,
                'title': item.chapter_title,
            }
    courses = []
    for course in by_course.values():
        course['sections'] = sorted(
            course['sections'].values(),
            key=lambda section: (section['department'], section['academic_level']),
        )
        course['chapters'] = sorted(
            course['chapters'].values(),
            key=lambda chapter: chapter['number'],
        )
        courses.append(course)
    courses.sort(key=lambda course: course['course_name'])
    if not courses:
        fallback_courses = {}
        for lecture in Lecture.objects.filter(teacher=teacher).select_related('course'):
            fallback_courses.setdefault(lecture.course_id, {
                'id': lecture.course_id,
                'course_name': lecture.course.course_name,
                'course_code': lecture.course.course_code,
                'sections': [],
            })
            section = {
                'department': lecture.department,
                'academic_level': lecture.academic_level,
            }
            if section not in fallback_courses[lecture.course_id]['sections']:
                fallback_courses[lecture.course_id]['sections'].append(section)
        return Response(demo_teacher_academic_options(
            courses=list(fallback_courses.values()) or None,
            sections=sections or None,
        ))
    return Response({'is_demo': False, 'sections': sections, 'exam_courses': courses})


@api_view(['GET', 'POST'])
@permission_classes([IsAuthenticated])
def teacher_mock_exams(request):
    teacher = _teacher_for(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)

    if request.method == 'GET':
        exams = MockExam.objects.filter(teacher=teacher).select_related('course').prefetch_related(
            'targets', 'questions',
        )
        data = MockExamTeacherSerializer(exams, many=True).data
        return Response(data if data else [demo_mock_exam()])

    payload = _request_data(request, file_key='file')
    serializer = MockExamUploadSerializer(data=payload)
    if not serializer.is_valid():
        return Response(
            {'message': 'بيانات الاختبار غير صالحة', 'errors': serializer.errors},
            status=status.HTTP_400_BAD_REQUEST,
        )
    data = serializer.validated_data
    try:
        course = Course.objects.get(pk=data['course_id'])
    except Course.DoesNotExist:
        return Response({'message': 'المقرر غير موجود'}, status=status.HTTP_404_NOT_FOUND)

    if not CurriculumItem.objects.filter(
        teacher=teacher,
        course=course,
    ).exists():
        return Response(
            {'message': 'يجب اختيار مقرر مسند إليك وله فصول مهيأة في الخطة والتقدم.'},
            status=status.HTTP_400_BAD_REQUEST,
        )

    chapter_numbers = set(
        CurriculumItem.objects.filter(
            teacher=teacher,
            course=course,
            chapter_number__gte=data['chapter_start'],
            chapter_number__lte=data['chapter_end'],
        ).values_list('chapter_number', flat=True)
    )
    requested_chapters = set(range(data['chapter_start'], data['chapter_end'] + 1))
    if not requested_chapters.issubset(chapter_numbers):
        return Response(
            {'message': 'نطاق الفصول المحدد لا يطابق فصول المقرر المهيأة في قاعدة البيانات.'},
            status=status.HTTP_400_BAD_REQUEST,
        )

    completed_sections = set(
        CurriculumItem.objects.filter(
            teacher=teacher,
            course=course,
            status=CurriculumItem.Status.STUDIED,
            is_locked=True,
        ).values_list('department', 'academic_level')
    )
    available_sections = {
        (department.strip().casefold(), level.strip().casefold())
        for department, level in completed_sections
        if _section_is_taught(teacher, course.id, department, level)
    }
    selected_sections = data['target_sections']
    if not available_sections:
        return Response(
            {'message': 'لا توجد فصول معتمدة لهذا المقرر والشعبة بعد.'},
            status=status.HTTP_409_CONFLICT,
        )
    for section in selected_sections:
        key = (
            section['department'].strip().casefold(),
            section['academic_level'].strip().casefold(),
        )
        if key not in available_sections:
            return Response(
                {'message': 'يجب أن يكون كل قسم مستهدف قد درس محتوى معتمداً ولديه مادة مرفوعة.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        completed_chapters = set(
            CurriculumItem.objects.filter(
                teacher=teacher,
                course=course,
                department__iexact=section['department'].strip(),
                academic_level__iexact=section['academic_level'].strip(),
                chapter_number__in=requested_chapters,
                status=CurriculumItem.Status.STUDIED,
                is_locked=True,
            ).values_list('chapter_number', flat=True)
        )
        if not requested_chapters.issubset(completed_chapters):
            return Response(
                {'message': 'يجب أن تكون جميع فصول النطاق معتمدة للقسم المستهدف.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

    try:
        questions = extract_questions(data['file'], data['file'].name)
    except QuestionDocumentError as error:
        return Response({'message': str(error)}, status=status.HTTP_400_BAD_REQUEST)

    with transaction.atomic():
        exam = MockExam.objects.create(
            teacher=teacher,
            course=course,
            description=data['description'].strip(),
            chapter_start=data['chapter_start'],
            chapter_end=data['chapter_end'],
        )
        MockExamTarget.objects.bulk_create([
            MockExamTarget(
                exam=exam,
                department=section['department'].strip(),
                academic_level=section['academic_level'].strip(),
            )
            for section in selected_sections
        ])
        MockExamQuestion.objects.bulk_create([
            MockExamQuestion(exam=exam, **question)
            for question in questions
        ])
        students = _eligible_exam_students(course, selected_sections)
        Notification.objects.bulk_create([
            Notification(
                student=student,
                title='اختبار تجريبي جديد',
                body=(
                    f'أُضيف اختبار تجريبي لمقرر {course.course_name} '
                    f'من الفصل {data["chapter_start"]} إلى {data["chapter_end"]}: '
                    f'{data["description"].strip()}'
                ),
            )
            for student in students
        ])
    exam = MockExam.objects.filter(pk=exam.pk).select_related('course').prefetch_related('targets', 'questions').get()
    return Response(MockExamTeacherSerializer(exam).data, status=status.HTTP_201_CREATED)


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def student_mock_exams(request):
    student = _student_for(request)
    if student is None:
        return Response({'message': 'يتطلب حساب طالب'}, status=status.HTTP_403_FORBIDDEN)
    exams = _student_exam_queryset(student).prefetch_related('questions')
    data = MockExamStudentSerializer(exams, many=True).data
    return Response(data if data else [demo_mock_exam(student=True)])


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def start_student_mock_exam(request, exam_id):
    student = _student_for(request)
    if student is None:
        return Response({'message': 'يتطلب حساب طالب'}, status=status.HTTP_403_FORBIDDEN)
    exam = _student_exam_or_none(student, exam_id)
    if exam is None:
        return Response({'message': 'الاختبار غير متاح لحسابك أو لشعبتك'}, status=status.HTTP_404_NOT_FOUND)
    with transaction.atomic():
        questions = list(exam.questions.all())
        attempt = MockExamAttempt.objects.create(
            exam=exam,
            student=student,
            question_count=len(questions),
        )
    return Response({
        'attempt': MockExamAttemptSerializer(attempt).data,
        'exam': MockExamStudentSerializer(exam).data,
        'questions': MockExamQuestionStudentSerializer(questions, many=True).data,
    }, status=status.HTTP_201_CREATED)


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def submit_student_mock_exam(request, attempt_id):
    student = _student_for(request)
    if student is None:
        return Response({'message': 'يتطلب حساب طالب'}, status=status.HTTP_403_FORBIDDEN)
    serializer = MockExamSubmitSerializer(data=request.data)
    if not serializer.is_valid():
        return Response(
            {'message': 'إجابات الاختبار غير صالحة', 'errors': serializer.errors},
            status=status.HTTP_400_BAD_REQUEST,
        )
    try:
        with transaction.atomic():
            attempt = MockExamAttempt.objects.select_for_update().filter(
                pk=attempt_id,
                student=student,
            ).select_related('exam__course').first()
            if attempt is None:
                return Response({'message': 'محاولة الاختبار غير موجودة'}, status=status.HTTP_404_NOT_FOUND)
            if attempt.submitted_at is not None:
                return Response({'message': 'تم تسليم هذا الاختبار مسبقاً'}, status=status.HTTP_409_CONFLICT)

            questions = list(attempt.exam.questions.all())
            question_by_id = {question.id: question for question in questions}
            supplied = {
                answer['question_id']: answer['answer'].strip()
                for answer in serializer.validated_data['answers']
            }
            if not set(supplied).issubset(question_by_id):
                return Response({'message': 'تتضمن الإجابات سؤالاً لا ينتمي إلى هذا الاختبار'},
                                status=status.HTTP_400_BAD_REQUEST)
            valid_answers = {
                question.id: {option['key'] for option in question.options}
                for question in questions
            }
            for question_id, answer in supplied.items():
                if answer and answer not in valid_answers[question_id]:
                    return Response({'message': 'إحدى الإجابات لا تطابق خيارات السؤال'},
                                    status=status.HTTP_400_BAD_REQUEST)

            answer_rows = []
            review = []
            score = 0
            for question in questions:
                answer = supplied.get(question.id, '')
                correct = answer != '' and answer == question.correct_answer
                score += int(correct)
                answer_rows.append(MockExamAnswer(
                    attempt=attempt,
                    question=question,
                    answer=answer,
                    is_correct=correct,
                ))
                review.append({
                    **MockExamQuestionStudentSerializer(question).data,
                    'your_answer': answer,
                    'correct_answer': question.correct_answer,
                    'is_correct': correct,
                })
            MockExamAnswer.objects.bulk_create(answer_rows)
            attempt.score = score
            attempt.submitted_at = timezone.now()
            attempt.save(update_fields=['score', 'submitted_at'])
    except MockExamAttempt.DoesNotExist:
        return Response({'message': 'محاولة الاختبار غير موجودة'}, status=status.HTTP_404_NOT_FOUND)

    return Response({
        'attempt_id': attempt.id,
        'score': score,
        'question_count': len(questions),
        'percentage': round((score / len(questions)) * 100, 2) if questions else 0,
        'review': review,
    })


@api_view(['GET', 'POST'])
@permission_classes([IsAuthenticated])
def teacher_announcements(request):
    teacher = _teacher_for(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)

    if request.method == 'GET':
        announcements = GeneralAnnouncement.objects.filter(teacher=teacher).prefetch_related(
            'targets', 'attachments',
        )
        return Response(GeneralAnnouncementSerializer(announcements, many=True).data)

    serializer = AnnouncementCreateSerializer(data=_request_data(request, attachments=True))
    if not serializer.is_valid():
        return Response(
            {'message': 'بيانات الرسالة أو المرفقات غير صالحة', 'errors': serializer.errors},
            status=status.HTTP_400_BAD_REQUEST,
        )
    data = serializer.validated_data
    sections = data['target_sections']
    if not _valid_teacher_targets(teacher, sections):
        return Response({'message': 'لا يمكنك إرسال رسالة إلى قسم لا تدرّسه.'},
                        status=status.HTTP_403_FORBIDDEN)

    with transaction.atomic():
        announcement = GeneralAnnouncement.objects.create(
            teacher=teacher,
            message=data['message'].strip(),
        )
        AnnouncementTarget.objects.bulk_create([
            AnnouncementTarget(
                announcement=announcement,
                department=section['department'].strip(),
                academic_level=section['academic_level'].strip(),
            )
            for section in sections
        ])
        for uploaded in data.get('attachments', []):
            original_name = os.path.basename(uploaded.name)[:255]
            AnnouncementAttachment.objects.create(
                announcement=announcement,
                file=uploaded,
                original_name=original_name,
                content_type=mimetypes.guess_type(original_name)[0] or 'application/octet-stream',
                file_size=uploaded.size,
            )
        students = Student.objects.filter(_student_section_filter(sections)).distinct()
        Notification.objects.bulk_create([
            Notification(
                student=student,
                title='رسالة عامة جديدة',
                body=data['message'].strip()[:1000],
            )
            for student in students
        ])
    announcement = GeneralAnnouncement.objects.filter(pk=announcement.pk).prefetch_related(
        'targets', 'attachments',
    ).get()
    return Response(GeneralAnnouncementSerializer(announcement).data, status=status.HTTP_201_CREATED)


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def student_announcements(request):
    student = _student_for(request)
    if student is None:
        return Response({'message': 'يتطلب حساب طالب'}, status=status.HTTP_403_FORBIDDEN)
    announcements = GeneralAnnouncement.objects.filter(
        targets__department__iexact=student.department,
        targets__academic_level__iexact=student.academic_level,
    ).select_related('teacher').prefetch_related('targets', 'attachments').distinct()
    return Response(GeneralAnnouncementSerializer(announcements, many=True).data)


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def download_student_announcement_attachment(request, announcement_id, attachment_id):
    student = _student_for(request)
    if student is None:
        return Response({'message': 'يتطلب حساب طالب'}, status=status.HTTP_403_FORBIDDEN)
    attachment = AnnouncementAttachment.objects.filter(
        pk=attachment_id,
        announcement_id=announcement_id,
        announcement__targets__department__iexact=student.department,
        announcement__targets__academic_level__iexact=student.academic_level,
    ).first()
    if attachment is None:
        return Response({'message': 'المرفق غير متاح لحسابك'}, status=status.HTTP_404_NOT_FOUND)
    try:
        file_handle = attachment.file.open('rb')
    except (FileNotFoundError, OSError):
        return Response({'message': 'ملف المرفق غير موجود على الخادم'}, status=status.HTTP_404_NOT_FOUND)
    return FileResponse(
        file_handle,
        as_attachment=True,
        filename=os.path.basename(attachment.original_name),
        content_type='application/octet-stream',
    )
