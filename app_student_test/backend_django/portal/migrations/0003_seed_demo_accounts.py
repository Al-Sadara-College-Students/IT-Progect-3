import datetime
from django.db import migrations
from django.contrib.auth.hashers import make_password


def seed(apps, schema_editor):
    User = apps.get_model('portal', 'User')
    Student = apps.get_model('portal', 'Student')
    Teacher = apps.get_model('portal', 'Teacher')
    Course = apps.get_model('portal', 'Course')
    Lecture = apps.get_model('portal', 'Lecture')
    Grade = apps.get_model('portal', 'Grade')
    Attendance = apps.get_model('portal', 'Attendance')
    AcademicProgress = apps.get_model('portal', 'AcademicProgress')

    student_user, _ = User.objects.get_or_create(
        email='student@university.edu',
        defaults={'role': 'student', 'is_active': True}
    )
    student_user.role = 'student'
    student_user.password = make_password('Student123!')
    student_user.save()
    student, _ = Student.objects.get_or_create(
        user=student_user,
        defaults={
            'student_number': '2026001',
            'full_name': 'محمد أحمد',
            'national_id': '100200300',
            'gender': 'ذكر',
            'phone': '777000111',
            'address': 'عدن',
            'college': 'الكلية التقنية',
            'department': 'قسم تكنولوجيا المعلومات',
            'major': 'تقنية المعلومات',
            'academic_level': 'المستوى الثالث',
        }
    )

    teacher_user, _ = User.objects.get_or_create(
        email='teacher@university.edu',
        defaults={'role': 'teacher', 'is_active': True}
    )
    teacher_user.role = 'teacher'
    teacher_user.password = make_password('Teacher123!')
    teacher_user.save()
    teacher, _ = Teacher.objects.get_or_create(
        user=teacher_user,
        defaults={
            'employee_number': 'T-2026-001',
            'full_name': 'د. سارة حسن',
            'college': 'الكلية التقنية',
            'department': 'قسم تكنولوجيا المعلومات',
            'phone': '777000222',
        }
    )

    course, _ = Course.objects.get_or_create(
        course_code='IT-301',
        defaults={'course_name': 'تطوير تطبيقات الويب', 'credit_hours': 3}
    )
    course2, _ = Course.objects.get_or_create(
        course_code='IT-302',
        defaults={'course_name': 'قواعد البيانات', 'credit_hours': 3}
    )
    today = datetime.date.today()
    Lecture.objects.get_or_create(
        teacher=teacher, course=course, lecture_date=today,
        start_time=datetime.time(8, 0), end_time=datetime.time(9, 30),
        defaults={'department': 'قسم تكنولوجيا المعلومات', 'academic_level': 'المستوى الثالث', 'hall': 'قاعة 201'}
    )
    Lecture.objects.get_or_create(
        teacher=teacher, course=course2, lecture_date=today + datetime.timedelta(days=1),
        start_time=datetime.time(10, 0), end_time=datetime.time(11, 30),
        defaults={'department': 'قسم تكنولوجيا المعلومات', 'academic_level': 'المستوى الثالث', 'hall': 'مختبر 4'}
    )
    Grade.objects.get_or_create(
        student=student, course=course, semester='الفصل الثاني',
        defaults={'assignments': 18, 'attendance_score': 9, 'practical': 20, 'theoretical': 28, 'participation': 8, 'grade': 83, 'status': 'ناجح'}
    )
    Attendance.objects.get_or_create(
        student=student, course=course, attendance_date=today,
        defaults={'status': 'حاضر'}
    )
    AcademicProgress.objects.get_or_create(
        teacher=teacher, course=course, department='قسم تكنولوجيا المعلومات',
        academic_level='المستوى الثالث',
        defaults={'completed_percentage': 68, 'last_topic': 'ربط الواجهات بخدمات REST'}
    )


def unseed(apps, schema_editor):
    User = apps.get_model('portal', 'User')
    User.objects.filter(email__in=['student@university.edu', 'teacher@university.edu']).delete()


class Migration(migrations.Migration):
    dependencies = [('portal', '0002_teacher_portal')]
    operations = [migrations.RunPython(seed, unseed)]
