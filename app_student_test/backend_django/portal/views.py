import datetime
import csv
import hashlib
import hmac
import io
import json
import secrets
from collections import defaultdict
from datetime import timedelta
from decimal import Decimal
from django.conf import settings
from django.db import connection, transaction, IntegrityError
from django.db.models import Q, Count, Prefetch
from django.http import HttpResponse
from django.utils import timezone
from rest_framework import status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework_simplejwt.tokens import RefreshToken
from django.contrib.auth import authenticate

from .models import (
    User, Student, Grade, Fee, Payment, Attendance, Notification,
    Teacher, Course, Lecture, LectureChangeRequest, CourseMaterial,
    AttendanceSession, SessionAttendance, CurriculumItem
)
from .demo_data import (
    demo_curriculum_item,
    demo_student_academic_record,
    demo_student_fee,
    demo_student_grade,
)
from .serializers import (
    StudentRegistrationSerializer, StudentSerializer, GradeSerializer, FeeSerializer,
    PaymentSerializer, AttendanceSerializer, NotificationSerializer,
    TeacherSerializer, LectureSerializer, LectureChangeSerializer,
    CourseMaterialSerializer, AttendanceSerializer,
    AttendanceSessionSerializer, SessionAttendanceSerializer,
    AttendanceSessionCreateSerializer, AttendanceSessionRenewSerializer,
    CurriculumItemSerializer,
    AttendanceScanSerializer, SessionAttendanceStatusSerializer
)


def _generate_student_number():
    year = datetime.date.today().year
    last = Student.objects.filter(student_number__startswith=str(year)).order_by('-student_number').first()
    if last and last.student_number.isdigit():
        return str(int(last.student_number) + 1)
    return f"{year}001"


@api_view(['GET'])
@permission_classes([AllowAny])
def health_check(_request):
    connection.ensure_connection()
    return Response({'status': 'ok', 'database': 'connected'})


@api_view(['POST'])
@permission_classes([AllowAny])
def register_student(request):
    serializer = StudentRegistrationSerializer(data=request.data)
    if not serializer.is_valid():
        return Response(
            {'message': 'بيانات التسجيل غير صالحة', 'errors': serializer.errors},
            status=status.HTTP_400_BAD_REQUEST
        )
    data = serializer.validated_data
    email = data['email'].strip().lower()

    if User.objects.filter(email=email).exists():
        return Response({'message': 'البريد الإلكتروني مسجل مسبقاً'}, status=status.HTTP_409_CONFLICT)

    national_id = data.get('national_id', '').strip() or None
    if national_id and Student.objects.filter(national_id=national_id).exists():
        return Response({'message': 'رقم الهوية مسجل مسبقاً'}, status=status.HTTP_409_CONFLICT)

    with transaction.atomic():
        user = User.objects.create_user(email=email, password=data['password'], role='student')
        student = Student.objects.create(
            user=user,
            student_number=_generate_student_number(),
            full_name=data['full_name'].strip(),
            national_id=national_id,
            birth_date=data.get('birth_date'),
            gender=data.get('gender', 'ذكر'),
            phone=data.get('phone', '').strip(),
            address=data.get('address', '').strip(),
            college=data.get('college', '').strip(),
            department=data.get('department', '').strip(),
            major=data.get('major', 'تقنية المعلومات').strip(),
            academic_level=data.get('academic_level', 'المستوى الأول').strip(),
            profile_image_base64=data.get('profile_image_base64')
        )
        Notification.objects.create(
            student=student,
            title='تم إنشاء حسابك بنجاح',
            body='أهلاً بك في بوابة الطالب الجامعية المتكاملة.'
        )

    refresh = RefreshToken.for_user(user)
    return Response({
        'token': str(refresh.access_token),
        'refresh': str(refresh),
        'student': StudentSerializer(student).data
    }, status=status.HTTP_201_CREATED)


@api_view(['POST'])
@permission_classes([AllowAny])
def login_student(request):
    email = str(request.data.get('email', '')).strip().lower()
    password = str(request.data.get('password', ''))
    user = authenticate(request, email=email, password=password)
    if not user:
        return Response({'message': 'البريد الإلكتروني أو كلمة المرور غير صحيحة'}, status=status.HTTP_401_UNAUTHORIZED)
    role = str(request.data.get('role', '')).strip().lower()
    if role == 'teacher':
        if user.role != 'teacher' or not hasattr(user, 'teacher_profile'):
            return Response({'message': 'هذه البيانات لا تخص حساب أستاذ'}, status=status.HTTP_401_UNAUTHORIZED)
        refresh = RefreshToken.for_user(user)
        return Response({
            'token': str(refresh.access_token),
            'refresh': str(refresh),
            'role': 'teacher',
            'teacher': TeacherSerializer(user.teacher_profile).data
        })
    if user.role != 'student' or not hasattr(user, 'student_profile'):
        return Response({'message': 'هذه البيانات لا تخص حساب طالب'}, status=status.HTTP_401_UNAUTHORIZED)
    refresh = RefreshToken.for_user(user)
    return Response({
        'token': str(refresh.access_token),
        'refresh': str(refresh),
        'role': 'student',
        'student': StudentSerializer(user.student_profile).data
    })


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def current_student(request):
    student = request.user.student_profile
    return Response({'student': StudentSerializer(student).data})


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def student_dashboard_bundle(request):
    # نقطة نهاية موحدة لجلب كل بيانات الطالب بانسيابية في طلب واحد
    if request.user.role != 'student' or not hasattr(request.user, 'student_profile'):
        return Response(
            {'message': 'يتطلب حساب طالب لعرض بيانات البوابة'},
            status=status.HTTP_403_FORBIDDEN,
        )
    student = request.user.student_profile
    grades = list(
        Grade.objects.filter(student=student)
        .select_related('course')
        .order_by('course__course_name')
    )
    fees = list(Fee.objects.filter(student=student).order_by('-due_date'))
    payments = Payment.objects.filter(student=student).order_by('-payment_date')
    demo_sections = []
    grade_data = GradeSerializer(grades, many=True).data
    if not grade_data:
        grade_data = [demo_student_grade()]
        demo_sections.append('النتائج')
    fee_data = FeeSerializer(fees, many=True).data
    if not fee_data:
        fee_data = [demo_student_fee()]
        demo_sections.append('الرسوم')
    legacy_attendance = Attendance.objects.filter(student=student).select_related('course').order_by('-attendance_date')
    session_attendance = SessionAttendance.objects.filter(
        student=student
    ).select_related('session__lecture__course').order_by('-session__lecture__lecture_date', '-recorded_at')
    session_keys = {
        (record.session.lecture.course_id, record.session.lecture.lecture_date)
        for record in session_attendance
    }
    attendance_data = AttendanceSerializer(
        [record for record in legacy_attendance
         if (record.course_id, record.attendance_date) not in session_keys],
        many=True,
    ).data
    attendance_data.extend(SessionAttendanceSerializer(session_attendance, many=True).data)
    attendance_data.sort(key=lambda item: (item['attendance_date'], item.get('recorded_at', '')), reverse=True)
    notifications = Notification.objects.filter(Q(student=student) | Q(student__isnull=True)).order_by('-created_date', '-id')
    materials = CourseMaterial.objects.filter(
        department__iexact=student.department,
        academic_level__iexact=student.academic_level
    ).select_related('course', 'teacher')
    curriculum = list(CurriculumItem.objects.filter(
        course__grades__student=student,
        department__iexact=student.department,
        academic_level__iexact=student.academic_level,
    ).select_related('course').distinct())
    curriculum_data = CurriculumItemSerializer(curriculum, many=True).data
    if not curriculum_data:
        demo_courses = {}
        for grade in grades:
            demo_courses.setdefault(grade.course_id, grade)
        curriculum_data = [
            demo_curriculum_item(
                course={
                    'id': grade.course_id,
                    'course_name': grade.course.course_name,
                    'course_code': grade.course.course_code,
                },
                department=student.department or None,
                academic_level=student.academic_level or None,
                item_id=-(index + 1),
            )
            for index, grade in enumerate(demo_courses.values())
        ] or [
            demo_curriculum_item(
                department=student.department or None,
                academic_level=student.academic_level or None,
            ),
        ]
        demo_sections.append('تقدم المنهج')

    avg_grade = (
        sum(float(grade['grade']) for grade in grade_data) / len(grade_data)
        if grade_data else 0
    )
    total_fees = sum(float(fee['amount']) for fee in fee_data)
    paid_fees = sum(float(fee['paid_amount']) for fee in fee_data)
    payment_percentage = (
        round(float(paid_fees / total_fees * 100), 2)
        if total_fees > 0 else 0
    )
    counted_attendance = [
        item for item in attendance_data if item['status'] != SessionAttendance.Status.EXCUSED
    ]
    total_att = len(counted_attendance)
    present_att = sum(item['status'] in (SessionAttendance.Status.PRESENT, SessionAttendance.Status.LATE)
                      for item in counted_attendance)
    absent_att = sum(item['status'] == SessionAttendance.Status.ABSENT for item in counted_attendance)
    attendance_rate = round((present_att / total_att) * 100) if total_att else 0
    minimum_attendance_rate = settings.ATTENDANCE_MINIMUM_RATE

    return Response({
        'student': StudentSerializer(student).data,
        'overview': {
            'average': round(float(avg_grade), 2),
            'courses_count': len(grade_data),
            'total_fees': float(total_fees),
            'paid_fees': float(paid_fees),
            'remaining_fees': float(total_fees - paid_fees),
            'payment_percentage': payment_percentage,
            'attendance_rate': attendance_rate,
            'attendance_minimum_rate': minimum_attendance_rate,
            'attendance_warning': bool(
                total_att and absent_att and attendance_rate <= minimum_attendance_rate + 5
            ),
        },
        'grades': grade_data,
        'fees': fee_data,
        'payments': PaymentSerializer(payments, many=True).data,
        'attendance': attendance_data,
        'notifications': NotificationSerializer(notifications, many=True).data,
        'materials': CourseMaterialSerializer(materials, many=True).data,
        'curriculum': curriculum_data,
        'is_demo': bool(demo_sections),
        'demo_sections': demo_sections,
    })


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def student_academic_record(request):
    if request.user.role != 'student' or not hasattr(request.user, 'student_profile'):
        return Response(
            {'message': 'يتطلب حساب طالب لعرض السجل الأكاديمي'},
            status=status.HTTP_403_FORBIDDEN,
        )

    student = request.user.student_profile
    raw_course_id = request.query_params.get('course_id')
    requested_course_id = None
    if raw_course_id:
        try:
            requested_course_id = int(raw_course_id)
        except ValueError:
            return Response(
                {'message': 'معرّف المقرر غير صالح'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if requested_course_id < 1:
            return Response(
                {'message': 'معرّف المقرر غير صالح'},
                status=status.HTTP_400_BAD_REQUEST,
            )
    grades = list(
        Grade.objects.filter(student=student)
        .select_related('course')
        .order_by(
            'academic_year_order',
            'academic_level_order',
            'semester_order',
            'academic_year',
            'academic_level',
            'semester',
            'course__course_name',
        )
    )
    if not grades:
        return Response(demo_student_academic_record())
    grouped = defaultdict(list)
    for grade in grades:
        key = (
            grade.academic_year_order,
            grade.academic_year,
            grade.academic_level_order,
            grade.academic_level,
            grade.semester_order,
            grade.semester,
        )
        grouped[key].append(grade)

    terms = []
    cumulative_weighted_total = Decimal('0')
    cumulative_credits = Decimal('0')
    for key, term_grades in grouped.items():
        term_weighted_total = Decimal('0')
        term_credits = Decimal('0')
        for grade in term_grades:
            credits = Decimal(max(grade.course.credit_hours, 0))
            if credits == 0:
                continue
            percentage = (
                grade.grade / grade.max_grade * Decimal('100')
                if grade.max_grade > 0 else Decimal('0')
            )
            term_weighted_total += percentage * credits
            term_credits += credits

        cumulative_weighted_total += term_weighted_total
        cumulative_credits += term_credits
        academic_year_order, academic_year, level_order, academic_level, semester_order, semester = key
        label = ' - '.join(
            value for value in (academic_year, academic_level, semester) if value
        )
        terms.append({
            'key': ':'.join(str(value) for value in key),
            'academic_year': academic_year,
            'academic_year_order': academic_year_order,
            'academic_level': academic_level,
            'academic_level_order': level_order,
            'semester': semester,
            'semester_order': semester_order,
            'label': label,
            'semester_average': (
                round(float(term_weighted_total / term_credits), 2)
                if term_credits else 0
            ),
            'cumulative_average': (
                round(float(cumulative_weighted_total / cumulative_credits), 2)
                if cumulative_credits else 0
            ),
            'courses': GradeSerializer(term_grades, many=True).data,
        })

    requested_year = request.query_params.get('academic_year')
    requested_level = request.query_params.get('academic_level')
    requested_semester = request.query_params.get('semester')
    if requested_year:
        terms = [term for term in terms if term['academic_year'] == requested_year]
    if requested_level:
        terms = [term for term in terms if term['academic_level'] == requested_level]
    if requested_semester:
        terms = [term for term in terms if term['semester'] == requested_semester]
    if requested_course_id is not None:
        for term in terms:
            term['courses'] = [
                course for course in term['courses']
                if course['course_id'] == requested_course_id
            ]
        terms = [term for term in terms if term['courses']]

    return Response({
        'is_demo': False,
        'terms': terms,
        'summary': {
            'terms_count': len(terms),
            'cumulative_average': (
                round(float(cumulative_weighted_total / cumulative_credits), 2)
                if cumulative_credits else 0
            ),
        },
    })


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def mark_notifications_read(request):
    if request.user.role != 'student' or not hasattr(request.user, 'student_profile'):
        return Response(
            {'message': 'يتطلب حساب طالب لتحديث الإشعارات'},
            status=status.HTTP_403_FORBIDDEN,
        )
    student = request.user.student_profile
    Notification.objects.filter(Q(student=student) | Q(student__isnull=True), is_read=False).update(is_read=True)
    return Response({'status': 'ok'})


def _require_teacher(request):
    if request.user.role != 'teacher' or not hasattr(request.user, 'teacher_profile'):
        return None
    return request.user.teacher_profile


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def teacher_dashboard_bundle(request):
    teacher = _require_teacher(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)
    lectures = Lecture.objects.filter(teacher=teacher).select_related('course').prefetch_related(
        'curriculum_items',
        Prefetch(
            'attendance_sessions',
            queryset=AttendanceSession.objects.prefetch_related('records').order_by('-created_at'),
        ),
    )
    changes = LectureChangeRequest.objects.filter(teacher=teacher).select_related('lecture', 'lecture__course')
    materials = CourseMaterial.objects.filter(teacher=teacher).select_related('course')
    departments = sorted(set(lectures.values_list('department', flat=True)))
    return Response({
        'teacher': TeacherSerializer(teacher).data,
        'lectures': LectureSerializer(lectures, many=True).data,
        'change_requests': LectureChangeSerializer(changes, many=True).data,
        'materials': CourseMaterialSerializer(materials, many=True).data,
        'departments': departments,
        'attendance_sessions': AttendanceSessionSerializer(
            _teacher_session_queryset(teacher), many=True,
        ).data,
        'overview': {
            'lectures_count': lectures.count(),
            'today_lectures_count': lectures.filter(lecture_date=timezone.localdate()).count(),
            'lectures_taught_count': lectures.filter(is_taught=True).count(),
            'lectures_completed_count': lectures.filter(is_completed=True).count(),
            'departments_count': len(departments),
            'materials_count': materials.count(),
            'pending_changes': changes.filter(status='قيد المراجعة').count(),
            'attendance_sessions_count': _teacher_session_queryset(teacher).count(),
            'attendance_records_count': SessionAttendance.objects.filter(
                session__lecture__teacher=teacher,
            ).count(),
        }
    })


def _session_token_hash(token):
    return hashlib.sha256(token.encode('utf-8')).hexdigest()


def _qr_payload(session, token):
    return json.dumps({
        'session_id': session.id,
        'token': token,
        'expires_at': session.expires_at.isoformat(),
    }, separators=(',', ':'))


def _teacher_session_queryset(teacher):
    return AttendanceSession.objects.filter(
        lecture__teacher=teacher,
    ).select_related('lecture__course').annotate(attendance_count=Count('records'))


def _teacher_session_or_404(teacher, session_id):
    return _teacher_session_queryset(teacher).filter(pk=session_id).first()


def _session_summary(session):
    counts = {
        item['status']: item['count']
        for item in session.records.values('status').annotate(count=Count('id'))
    }
    return {
        'session': AttendanceSessionSerializer(session).data,
        'records': SessionAttendanceSerializer(
            session.records.select_related('student', 'session__lecture__course').all(),
            many=True,
        ).data,
        'counts': {
            'present': counts.get(SessionAttendance.Status.PRESENT, 0),
            'late': counts.get(SessionAttendance.Status.LATE, 0),
            'absent': counts.get(SessionAttendance.Status.ABSENT, 0),
            'excused': counts.get(SessionAttendance.Status.EXCUSED, 0),
            'total': sum(counts.values()),
        },
    }


@api_view(['GET', 'POST'])
@permission_classes([IsAuthenticated])
def teacher_attendance_sessions(request):
    teacher = _require_teacher(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)

    if request.method == 'GET':
        sessions = _teacher_session_queryset(teacher)
        lecture_id = request.query_params.get('lecture_id')
        if lecture_id:
            try:
                lecture_id = int(lecture_id)
            except ValueError:
                return Response({'message': 'معرّف المحاضرة غير صالح'}, status=status.HTTP_400_BAD_REQUEST)
            if lecture_id < 1:
                return Response({'message': 'معرّف المحاضرة غير صالح'}, status=status.HTTP_400_BAD_REQUEST)
            sessions = sessions.filter(lecture_id=lecture_id)
        return Response(AttendanceSessionSerializer(sessions, many=True).data)

    serializer = AttendanceSessionCreateSerializer(data=request.data)
    if not serializer.is_valid():
        return Response({'message': 'بيانات جلسة الحضور غير صالحة', 'errors': serializer.errors},
                        status=status.HTTP_400_BAD_REQUEST)
    try:
        lecture = Lecture.objects.get(pk=serializer.validated_data['lecture_id'], teacher=teacher)
    except Lecture.DoesNotExist:
        return Response({'message': 'المحاضرة غير موجودة أو لا تتبع حسابك'}, status=status.HTTP_404_NOT_FOUND)

    token = secrets.token_urlsafe(32)
    try:
        with transaction.atomic():
            session = AttendanceSession.objects.create(
                lecture=lecture,
                token_hash=_session_token_hash(token),
                expires_at=timezone.now() + timedelta(seconds=serializer.validated_data['validity_seconds']),
            )
    except IntegrityError:
        return Response({'message': 'توجد جلسة حضور مفتوحة لهذه المحاضرة؛ أغلقها أو جددها أولاً'},
                        status=status.HTTP_409_CONFLICT)
    session = _teacher_session_queryset(teacher).get(pk=session.pk)
    return Response({
        'session': AttendanceSessionSerializer(session).data,
        'token': token,
        'qr_payload': _qr_payload(session, token),
    }, status=status.HTTP_201_CREATED)


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def teacher_attendance_session_detail(request, session_id):
    teacher = _require_teacher(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)
    session = _teacher_session_or_404(teacher, session_id)
    if session is None:
        return Response({'message': 'جلسة الحضور غير موجودة'}, status=status.HTTP_404_NOT_FOUND)
    return Response(_session_summary(session))


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def renew_attendance_session(request, session_id):
    teacher = _require_teacher(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)
    serializer = AttendanceSessionRenewSerializer(data=request.data)
    if not serializer.is_valid():
        return Response({'message': 'مدة الصلاحية غير صالحة', 'errors': serializer.errors},
                        status=status.HTTP_400_BAD_REQUEST)
    token = secrets.token_urlsafe(32)
    with transaction.atomic():
        session = AttendanceSession.objects.select_for_update().filter(
            pk=session_id, lecture__teacher=teacher,
        ).first()
        if session is None:
            return Response({'message': 'جلسة الحضور غير موجودة'}, status=status.HTTP_404_NOT_FOUND)
        if not session.is_open:
            return Response({'message': 'جلسة الحضور مغلقة'}, status=status.HTTP_409_CONFLICT)
        session.token_hash = _session_token_hash(token)
        session.expires_at = timezone.now() + timedelta(seconds=serializer.validated_data['validity_seconds'])
        session.save(update_fields=['token_hash', 'expires_at'])
    session = _teacher_session_queryset(teacher).get(pk=session_id)
    return Response({
        'session': AttendanceSessionSerializer(session).data,
        'token': token,
        'qr_payload': _qr_payload(session, token),
    })


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def close_attendance_session(request, session_id):
    teacher = _require_teacher(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)
    with transaction.atomic():
        session = AttendanceSession.objects.select_for_update().filter(
            pk=session_id, lecture__teacher=teacher,
        ).select_related('lecture').first()
        if session is None:
            return Response({'message': 'جلسة الحضور غير موجودة'}, status=status.HTTP_404_NOT_FOUND)
        if session.is_open:
            eligible_ids = Grade.objects.filter(
                course=session.lecture.course,
                student__department__iexact=session.lecture.department,
                student__academic_level__iexact=session.lecture.academic_level,
            ).values_list('student_id', flat=True).distinct()
            SessionAttendance.objects.bulk_create(
                [
                    SessionAttendance(
                        session=session,
                        student_id=student_id,
                        status=SessionAttendance.Status.ABSENT,
                    )
                    for student_id in eligible_ids
                ],
                ignore_conflicts=True,
            )
            session.is_open = False
            session.closed_at = timezone.now()
            session.save(update_fields=['is_open', 'closed_at'])
    session = _teacher_session_queryset(teacher).get(pk=session_id)
    return Response(_session_summary(session))


@api_view(['PATCH'])
@permission_classes([IsAuthenticated])
def update_session_attendance(request, session_id, record_id):
    teacher = _require_teacher(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)
    serializer = SessionAttendanceStatusSerializer(data=request.data)
    if not serializer.is_valid():
        return Response({'message': 'حالة الحضور غير صالحة', 'errors': serializer.errors},
                        status=status.HTTP_400_BAD_REQUEST)
    record = SessionAttendance.objects.filter(
        pk=record_id, session_id=session_id, session__lecture__teacher=teacher,
    ).select_related('student', 'session__lecture__course').first()
    if record is None:
        return Response({'message': 'سجل الحضور غير موجود'}, status=status.HTTP_404_NOT_FOUND)
    record.status = serializer.validated_data['status']
    record.save(update_fields=['status', 'updated_at'])
    return Response(SessionAttendanceSerializer(record).data)


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def student_scan_attendance(request):
    if request.user.role != 'student' or not hasattr(request.user, 'student_profile'):
        return Response({'message': 'يتطلب تسجيل الدخول بحساب طالب'}, status=status.HTTP_403_FORBIDDEN)
    serializer = AttendanceScanSerializer(data=request.data)
    if not serializer.is_valid():
        return Response({'message': 'بيانات رمز الحضور غير صالحة', 'errors': serializer.errors},
                        status=status.HTTP_400_BAD_REQUEST)
    student = request.user.student_profile
    try:
        with transaction.atomic():
            session = AttendanceSession.objects.select_for_update().select_related(
                'lecture__course',
            ).get(pk=serializer.validated_data['session_id'])
            supplied_hash = _session_token_hash(serializer.validated_data['token'])
            if not hmac.compare_digest(session.token_hash, supplied_hash):
                return Response({'message': 'رمز QR غير صحيح أو تم تجديده'}, status=status.HTTP_403_FORBIDDEN)
            if not session.is_open:
                return Response({'message': 'أغلقت جلسة الحضور'}, status=status.HTTP_409_CONFLICT)
            if session.expires_at <= timezone.now():
                return Response({'message': 'انتهت صلاحية رمز QR؛ اطلب من الأستاذ تجديده'},
                                status=status.HTTP_410_GONE)

            lecture = session.lecture
            enrolled = Grade.objects.filter(student=student, course=lecture.course).exists()
            same_section = (
                student.department.strip().casefold() == lecture.department.strip().casefold()
                and student.academic_level.strip().casefold() == lecture.academic_level.strip().casefold()
            )
            if not enrolled or not same_section:
                return Response({'message': 'أنت غير مسجل في هذا المقرر أو الشعبة'},
                                status=status.HTTP_403_FORBIDDEN)
            record = SessionAttendance.objects.create(
                session=session,
                student=student,
                status=SessionAttendance.Status.PRESENT,
            )
    except AttendanceSession.DoesNotExist:
        return Response({'message': 'جلسة الحضور غير موجودة'}, status=status.HTTP_404_NOT_FOUND)
    except IntegrityError:
        return Response({'message': 'تم تسجيل حضورك مسبقاً في هذه الجلسة'}, status=status.HTTP_409_CONFLICT)
    return Response({
        'message': 'تم تسجيل حضورك بنجاح',
        'attendance': SessionAttendanceSerializer(record).data,
    }, status=status.HTTP_201_CREATED)


def _csv_safe(value):
    text = '' if value is None else str(value)
    return f"'{text}" if text.startswith(('=', '+', '-', '@', '\t', '\r')) else text


@api_view(['GET'])
@permission_classes([IsAuthenticated])
def export_teacher_attendance(request):
    teacher = _require_teacher(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)
    records = SessionAttendance.objects.filter(
        session__lecture__teacher=teacher,
    ).select_related('student', 'session__lecture__course')
    lecture_id = request.query_params.get('lecture_id')
    if lecture_id:
        try:
            lecture_id = int(lecture_id)
        except ValueError:
            return Response({'message': 'معرّف المحاضرة غير صالح'}, status=status.HTTP_400_BAD_REQUEST)
        if lecture_id < 1:
            return Response({'message': 'معرّف المحاضرة غير صالح'}, status=status.HTTP_400_BAD_REQUEST)
        records = records.filter(session__lecture_id=lecture_id)
    response = HttpResponse(content_type='text/csv; charset=utf-8')
    response['Content-Disposition'] = 'attachment; filename="attendance-report.csv"'
    response.write('\ufeff')
    writer = csv.writer(response)
    writer.writerow(['المقرر', 'القسم', 'المستوى', 'تاريخ المحاضرة', 'الرقم الجامعي', 'اسم الطالب', 'الحالة'])
    for record in records.order_by('session__lecture__lecture_date', 'student__student_number'):
        lecture = record.session.lecture
        writer.writerow([
            _csv_safe(lecture.course.course_name),
            _csv_safe(lecture.department),
            _csv_safe(lecture.academic_level),
            lecture.lecture_date.isoformat(),
            _csv_safe(record.student.student_number),
            _csv_safe(record.student.full_name),
            _csv_safe(record.status),
        ])
    return response


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def request_lecture_change(request):
    teacher = _require_teacher(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)
    lecture_id = request.data.get('lecture')
    try:
        lecture = Lecture.objects.select_related('course').get(id=lecture_id, teacher=teacher)
    except Lecture.DoesNotExist:
        return Response({'message': 'المحاضرة غير موجودة'}, status=status.HTTP_404_NOT_FOUND)
    change = LectureChangeRequest.objects.create(
        lecture=lecture,
        teacher=teacher,
        request_type=str(request.data.get('request_type', 'تأجيل')),
        requested_date=request.data.get('requested_date') or None,
        requested_time=request.data.get('requested_time') or None,
        reason=str(request.data.get('reason', '')).strip(),
    )
    return Response(LectureChangeSerializer(change).data, status=status.HTTP_201_CREATED)


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def upload_course_material(request):
    teacher = _require_teacher(request)
    if teacher is None:
        return Response({'message': 'يتطلب حساب أستاذ'}, status=status.HTTP_403_FORBIDDEN)
    course_id = request.data.get('course')
    title = str(request.data.get('title', '')).strip()
    file_name = str(request.data.get('file_name', '')).strip()
    file_base64 = str(request.data.get('file_base64', '')).strip()
    department = str(request.data.get('department', '')).strip()
    level = str(request.data.get('academic_level', '')).strip()
    if not all([course_id, title, file_name, file_base64, department]):
        return Response({'message': 'يرجى استكمال بيانات رفع المحضر'}, status=status.HTTP_400_BAD_REQUEST)
    try:
        course = Course.objects.get(id=course_id)
    except Course.DoesNotExist:
        return Response({'message': 'المادة غير موجودة'}, status=status.HTTP_404_NOT_FOUND)
    extension = file_name.lower().rsplit('.', 1)[-1] if '.' in file_name else ''
    if extension not in ('pdf', 'doc', 'docx'):
        return Response({'message': 'يُسمح فقط بملفات PDF أو Word'}, status=status.HTTP_400_BAD_REQUEST)
    material = CourseMaterial.objects.create(
        teacher=teacher, course=course, department=department, academic_level=level,
        title=title, file_name=file_name, file_type=extension, file_base64=file_base64
    )
    return Response(CourseMaterialSerializer(material).data, status=status.HTTP_201_CREATED)
