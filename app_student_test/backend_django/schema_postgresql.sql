-- Do not apply this legacy SQL manually. Django migrations are authoritative:
-- run manage.py migrate (the Windows launcher does this before starting Django).
CREATE TABLE IF NOT EXISTS auth_user_custom (
    id SERIAL PRIMARY KEY,
    email VARCHAR(255) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    role VARCHAR(32) NOT NULL DEFAULT 'student',
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    is_staff BOOLEAN NOT NULL DEFAULT FALSE,
    is_superuser BOOLEAN NOT NULL DEFAULT FALSE,
    last_login TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS students (
    id SERIAL PRIMARY KEY,
    user_id INTEGER UNIQUE NOT NULL REFERENCES auth_user_custom(id) ON DELETE CASCADE,
    student_number VARCHAR(32) UNIQUE NOT NULL,
    full_name VARCHAR(150) NOT NULL,
    national_id VARCHAR(50) UNIQUE,
    birth_date DATE,
    gender VARCHAR(16) DEFAULT 'ذكر',
    phone VARCHAR(30),
    address TEXT,
    college VARCHAR(120),
    department VARCHAR(120),
    major VARCHAR(120) NOT NULL,
    academic_level VARCHAR(50) NOT NULL DEFAULT 'المستوى الأول',
    profile_image_base64 TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS courses (
    id SERIAL PRIMARY KEY,
    course_code VARCHAR(32) UNIQUE NOT NULL,
    course_name VARCHAR(150) NOT NULL,
    credit_hours INTEGER NOT NULL DEFAULT 3
);

CREATE TABLE IF NOT EXISTS grades (
    id SERIAL PRIMARY KEY,
    student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    course_id INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
    semester VARCHAR(50) NOT NULL DEFAULT 'الفصل الأول',
    assignments NUMERIC(5,2) NOT NULL DEFAULT 0,
    attendance_score NUMERIC(5,2) NOT NULL DEFAULT 0,
    practical NUMERIC(5,2) NOT NULL DEFAULT 0,
    theoretical NUMERIC(5,2) NOT NULL DEFAULT 0,
    participation NUMERIC(5,2) NOT NULL DEFAULT 0,
    grade NUMERIC(5,2) NOT NULL DEFAULT 0,
    max_grade NUMERIC(5,2) NOT NULL DEFAULT 100,
    status VARCHAR(32) NOT NULL DEFAULT 'ناجح',
    UNIQUE(student_id, course_id, semester)
);

CREATE TABLE IF NOT EXISTS fees (
    id SERIAL PRIMARY KEY,
    student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    description VARCHAR(200) NOT NULL,
    amount NUMERIC(12,2) NOT NULL,
    paid_amount NUMERIC(12,2) NOT NULL DEFAULT 0,
    due_date DATE
);

CREATE TABLE IF NOT EXISTS payments (
    id SERIAL PRIMARY KEY,
    student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    fee_id INTEGER REFERENCES fees(id) ON DELETE SET NULL,
    title VARCHAR(200) NOT NULL,
    amount NUMERIC(12,2) NOT NULL,
    payment_date DATE NOT NULL,
    method VARCHAR(64) NOT NULL DEFAULT 'نقداً'
);

CREATE TABLE IF NOT EXISTS attendance (
    id SERIAL PRIMARY KEY,
    student_id INTEGER NOT NULL REFERENCES students(id) ON DELETE CASCADE,
    course_id INTEGER NOT NULL REFERENCES courses(id) ON DELETE CASCADE,
    attendance_date DATE NOT NULL,
    status VARCHAR(32) NOT NULL DEFAULT 'حاضر',
    UNIQUE(student_id, course_id, attendance_date)
);

CREATE TABLE IF NOT EXISTS notifications (
    id SERIAL PRIMARY KEY,
    student_id INTEGER REFERENCES students(id) ON DELETE CASCADE,
    title VARCHAR(200) NOT NULL,
    body TEXT NOT NULL,
    created_date DATE NOT NULL DEFAULT CURRENT_DATE,
    is_read BOOLEAN NOT NULL DEFAULT FALSE
);
