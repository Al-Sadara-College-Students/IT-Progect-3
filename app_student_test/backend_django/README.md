# تشغيل التطبيق

## الخادم وقاعدة البيانات

تأكد من تشغيل PostgreSQL وإنشاء قاعدة البيانات `it_project3_db`. لا حاجة لإنشاء الجداول يدوياً؛ يطبّق سكربت التشغيل ترحيلات Django قبل بدء الخادم.

في PowerShell، من مجلد `backend_django`:

```powershell
$env:DB_NAME = "it_project3_db"
$env:DB_USER = "postgres"
$env:DB_PASSWORD = "123"
cmd /c run_backend.bat
```

يبقى الخادم عاملاً على `http://127.0.0.1:8000`. ولتشغيله يدوياً بدلاً من السكربت، نفّذ `python manage.py migrate` ثم `python manage.py runserver 0.0.0.0:8000`.

## تطبيق Flutter

من مجلد `frontend_flutter`:

```powershell
flutter pub get
flutter run
```

يتصل التطبيق افتراضياً بـ `http://127.0.0.1:8000`. لمحاكي Android استخدم:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

يجب تغيير مفتاح Django السري، وتعطيل وضع التصحيح، وتقييد مصادر CORS قبل النشر.

## تسجيل الحضور باستخدام QR

يبدأ الأستاذ جلسة من تبويب **الحضور** باختيار محاضرة ومدة صلاحية بين 30 و3600 ثانية. رمز QR يحتوي على معرّف الجلسة ورمز عشوائي؛ يُخزّن الخادم بصمة الرمز فقط، ويؤدي التجديد إلى إبطال الرمز السابق. تتطلب المصادقة JWT، ويُقبل الطالب فقط إذا كان لديه سجل مقرر (`Grade`) وكانت شعبته ومستواه مطابقين للمحاضرة. عند إغلاق الجلسة تُنشأ سجلات الغياب للطلاب المسجلين في المقرر والشعبة ممن لم يسجلوا حضوراً.

نقاط النهاية:

- `POST /api/teacher/attendance/sessions/` لبدء جلسة.
- `POST /api/teacher/attendance/sessions/<id>/renew/` لتجديد QR.
- `GET /api/teacher/attendance/sessions/<id>/` لتحديث قائمة الحضور.
- `POST /api/teacher/attendance/sessions/<id>/close/` لإغلاق الجلسة.
- `PATCH /api/teacher/attendance/sessions/<id>/records/<record_id>/` لتعديل الحالة.
- `GET /api/teacher/attendance/export/` لتصدير CSV، ويمكن تحديد `lecture_id`.
- `POST /api/student/attendance/scan/` لتسجيل الطالب باستخدام `session_id` و`token`.

تحتاج شاشة المسح إلى إذن الكاميرا. على الويب استخدم `localhost` أو موقعاً يعمل عبر HTTPS؛ وللهواتف يجب ضبط عنوان الخادم عبر `API_BASE_URL` كما في التعليمات أعلاه.
حد التنبيه الافتراضي هو 75% حضور؛ غيّره عبر متغير البيئة `ATTENDANCE_MINIMUM_RATE` إذا كانت لائحة الجامعة تعتمد نسبة أخرى.
