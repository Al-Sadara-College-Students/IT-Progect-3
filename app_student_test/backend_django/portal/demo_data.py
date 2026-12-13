from datetime import timedelta

from django.utils import timezone


DEMO_COURSE = {
    'id': 0,
    'course_name': 'مقرر تجريبي',
    'course_code': 'DEMO-101',
}
DEMO_SECTION = {
    'department': 'قسم تجريبي',
    'academic_level': 'المستوى الأول',
}


def demo_curriculum_item(
    *,
    course=None,
    department=None,
    academic_level=None,
    item_id=0,
):
    now = timezone.now()
    course_data = course or DEMO_COURSE
    return {
        'id': item_id,
        'course': course_data['id'],
        'course_name': course_data['course_name'],
        'course_code': course_data['course_code'],
        'department': department or DEMO_SECTION['department'],
        'academic_level': academic_level or DEMO_SECTION['academic_level'],
        'lecture_title': 'محاضرة عرض تجريبية',
        'chapter_title': 'الفصل الأول',
        'chapter_number': 1,
        'page_start': 8,
        'page_end': 30,
        'progress_page': 15,
        'status': 'جاري الدراسة',
        'is_locked': False,
        'locked_at': None,
        'created_at': now.isoformat(),
        'updated_at': now.isoformat(),
        'course_progress_percentage': 34.78,
        'history': [
            {
                'id': -2,
                'current_page': 13,
                'progress_percentage': 26.09,
                'created_at': (now - timedelta(days=2)).isoformat(),
            },
            {
                'id': -1,
                'current_page': 15,
                'progress_percentage': 34.78,
                'created_at': (now - timedelta(days=1)).isoformat(),
            },
        ],
        'is_demo': True,
    }


def demo_teacher_academic_options(courses=None, sections=None):
    course_options = []
    for course in courses or [DEMO_COURSE]:
        course_options.append({
            **course,
            'progress_percentage': 0 if courses else 34.78,
            'sections': course.get('sections', sections or [DEMO_SECTION]),
            'chapters': [
                {'number': 1, 'title': 'الفصل الأول'},
                {'number': 2, 'title': 'الفصل الثاني'},
            ],
            'is_demo': True,
        })
    return {
        'is_demo': True,
        'sections': sections or [DEMO_SECTION],
        'exam_courses': course_options,
    }


def demo_mock_exam(*, student=False):
    exam = {
        'id': 0,
        'course_name': DEMO_COURSE['course_name'],
        'course_code': DEMO_COURSE['course_code'],
        'chapter_start': 1,
        'chapter_end': 2,
        'description': 'مثال توضيحي لاختبار على الفصول السابقة',
        'question_count': 2,
        'created_at': timezone.now().isoformat(),
        'is_published': True,
        'is_demo': True,
    }
    if not student:
        exam['target_sections'] = [DEMO_SECTION]
    return exam


def demo_student_grade():
    return {
        'id': 0,
        'course_id': DEMO_COURSE['id'],
        'course_name': DEMO_COURSE['course_name'],
        'course_code': DEMO_COURSE['course_code'],
        'course_credit_hours': 3,
        'academic_year': 'السنة الأولى',
        'academic_year_order': 1,
        'academic_level': 'المستوى الأول',
        'academic_level_order': 1,
        'semester': 'الفصل الأول',
        'semester_order': 1,
        'assignments': 18,
        'attendance_score': 9,
        'practical': 17,
        'theoretical': 38,
        'participation': 8,
        'grade': 90,
        'max_grade': 100,
        'grade_percentage': 90,
        'status': 'ناجح',
        'is_demo': True,
    }


def demo_student_fee():
    return {
        'id': 0,
        'description': 'رسوم فصل دراسي تجريبية',
        'amount': '120000.00',
        'paid_amount': '45000.00',
        'remaining_amount': '75000.00',
        'payment_percentage': 37.5,
        'due_date': None,
        'is_demo': True,
    }


def demo_student_academic_record():
    course = demo_student_grade()
    return {
        'is_demo': True,
        'terms': [{
            'key': '1:السنة الأولى:1:المستوى الأول:1:الفصل الأول',
            'academic_year': 'السنة الأولى',
            'academic_year_order': 1,
            'academic_level': 'المستوى الأول',
            'academic_level_order': 1,
            'semester': 'الفصل الأول',
            'semester_order': 1,
            'label': 'السنة الأولى - المستوى الأول - الفصل الأول',
            'semester_average': 90,
            'cumulative_average': 90,
            'courses': [course],
        }],
        'summary': {
            'terms_count': 1,
            'cumulative_average': 90,
        },
    }
