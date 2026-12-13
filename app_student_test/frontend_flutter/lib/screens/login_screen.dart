import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/app_constants.dart';
import '../services/django_api_service.dart';

class LoginScreen extends StatefulWidget {
  final ValueChanged<Map<String, dynamic>> onLogin;
  const LoginScreen({super.key, required this.onLogin});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _api = DjangoApiService();
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  final nationalId = TextEditingController();
  final birthDate = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();

  bool obscure = true;
  bool register = false;
  bool loading = false;
  String error = '';
  String role = 'student';

  String gender = 'ذكر';
  String level = 'المستوى الأول';
  String college = 'الكلية التقنية';
  String department = 'قسم تكنولوجيا المعلومات';
  String major = 'تقنية المعلومات';
  Uint8List? profileImageBytes;
  String? profileImageBase64;

  Future<void> _pickImage(ImageSource source) async {
    try {
      final image = await ImagePicker().pickImage(source: source, imageQuality: 80, maxWidth: 900);
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      setState(() {
        profileImageBytes = bytes;
        profileImageBase64 = base64Encode(bytes);
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر الوصول إلى الصورة أو الكاميرا')),
      );
    }
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 19, now.month, now.day),
      firstDate: DateTime(1950),
      lastDate: now,
    );
    if (date != null) {
      birthDate.text =
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    }
  }

  Future<void> _submit() async {
    setState(() {
      loading = true;
      error = '';
    });
    try {
      Map<String, dynamic> student;
      if (register) {
        if (name.text.trim().isEmpty || email.text.trim().isEmpty || password.text.length < 6) {
          throw Exception('يرجى إدخال الاسم والبريد وكلمة مرور لا تقل عن 6 أحرف');
        }
        student = await _api.register({
          'full_name': name.text.trim(),
          'national_id': nationalId.text.trim(),
          'birth_date': birthDate.text.trim().isEmpty ? null : birthDate.text.trim(),
          'gender': gender,
          'email': email.text.trim(),
          'password': password.text,
          'phone': phone.text.trim(),
          'address': address.text.trim(),
          'college': college,
          'department': department,
          'major': major,
          'academic_level': level,
          'profile_image_base64': profileImageBase64,
        });
      } else {
        final loginResult = await _api.login(email.text, password.text, role: role);
        if (!mounted) return;
        widget.onLogin(loginResult);
        return;
      }
      if (!mounted) return;
      widget.onLogin({'role': 'student', 'student': student});
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > 760;
        return Row(
          children: [
            if (wide && !register)
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [Color(0xFF39266E), Color(0xFF8065C9)],
                    ),
                  ),
                  child: const Center(
                    child: Padding(
                      padding: EdgeInsets.all(48),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.school_rounded, color: Colors.white, size: 82),
                          SizedBox(height: 24),
                          Text('بوابة الطالب الجامعية',
                              style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
                          SizedBox(height: 12),
                          Text('متصلة مباشرة بخادم Django وقاعدة بيانات PostgreSQL',
                              style: TextStyle(color: Colors.white70, fontSize: 16)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!wide) const Icon(Icons.school_rounded, size: 58, color: kPurple),
                        const SizedBox(height: 16),
                        if (!register) ...[
                          SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(value: 'student', icon: Icon(Icons.school_outlined), label: Text('طالب')),
                              ButtonSegment(value: 'teacher', icon: Icon(Icons.person_outline), label: Text('أستاذ')),
                            ],
                            selected: {role},
                            onSelectionChanged: (values) => setState(() {
                              role = values.first;
                              error = '';
                              if (role == 'student') {
                                email.text = 'student@university.edu';
                                password.text = 'Student123!';
                              } else {
                                email.text = 'teacher@university.edu';
                                password.text = 'Teacher123!';
                              }
                            }),
                          ),
                          const SizedBox(height: 16),
                        ],
                        Text(register ? 'إنشاء حساب طالب' : 'مرحباً بعودتك',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: kDark)),
                        const SizedBox(height: 24),
                        if (register) ...[
                          _buildField(name, 'الاسم الكامل', Icons.person_outline),
                          const SizedBox(height: 12),
                          _buildField(nationalId, 'الرقم الوطني أو رقم الهوية', Icons.badge_outlined),
                          const SizedBox(height: 12),
                          TextField(
                            controller: birthDate,
                            readOnly: true,
                            onTap: _pickBirthDate,
                            decoration: InputDecoration(
                              labelText: 'تاريخ الميلاد',
                              prefixIcon: const Icon(Icons.calendar_month_outlined),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: gender,
                            decoration: InputDecoration(
                              labelText: 'الجنس',
                              prefixIcon: const Icon(Icons.people_outline),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'ذكر', child: Text('ذكر')),
                              DropdownMenuItem(value: 'أنثى', child: Text('أنثى')),
                            ],
                            onChanged: (v) => setState(() => gender = v ?? 'ذكر'),
                          ),
                          const SizedBox(height: 12),
                          _buildField(phone, 'رقم الهاتف', Icons.phone_outlined),
                          const SizedBox(height: 12),
                          _buildField(address, 'العنوان', Icons.location_on_outlined),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: college,
                            decoration: InputDecoration(
                              labelText: 'الكلية',
                              prefixIcon: const Icon(Icons.account_balance_outlined),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            items: kAcademicOptions.keys
                                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                                .toList(),
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() {
                                college = v;
                                department = kAcademicOptions[college]!.keys.first;
                                major = kAcademicOptions[college]![department]!.first;
                              });
                            },
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: department,
                            decoration: InputDecoration(
                              labelText: 'القسم العلمي',
                              prefixIcon: const Icon(Icons.category_outlined),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            items: kAcademicOptions[college]!
                                .keys
                                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                                .toList(),
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() {
                                department = v;
                                major = kAcademicOptions[college]![department]!.first;
                              });
                            },
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: major,
                            decoration: InputDecoration(
                              labelText: 'التخصص',
                              prefixIcon: const Icon(Icons.school_outlined),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            items: kAcademicOptions[college]![department]!
                                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                                .toList(),
                            onChanged: (v) => setState(() => major = v ?? major),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: level,
                            decoration: InputDecoration(
                              labelText: 'المستوى الدراسي',
                              prefixIcon: const Icon(Icons.layers_outlined),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            items: const [
                              DropdownMenuItem(value: 'المستوى الأول', child: Text('المستوى الأول')),
                              DropdownMenuItem(value: 'المستوى الثاني', child: Text('المستوى الثاني')),
                              DropdownMenuItem(value: 'المستوى الثالث', child: Text('المستوى الثالث')),
                              DropdownMenuItem(value: 'المستوى الرابع', child: Text('المستوى الرابع')),
                            ],
                            onChanged: (v) => setState(() => level = v ?? 'المستوى الأول'),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => _pickImage(ImageSource.gallery),
                            icon: const Icon(Icons.upload_outlined),
                            label: Text(profileImageBytes == null ? 'رفع صورة شخصية' : 'تم اختيار الصورة'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        _buildField(email, 'البريد الإلكتروني', Icons.email_outlined),
                        const SizedBox(height: 12),
                        TextField(
                          controller: password,
                          obscureText: obscure,
                          decoration: InputDecoration(
                            labelText: 'كلمة المرور',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                              onPressed: () => setState(() => obscure = !obscure),
                            ),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                        if (error.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(error, style: const TextStyle(color: Colors.red)),
                          ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: loading ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: kPurple,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: loading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : Text(register ? 'إنشاء الحساب' : 'تسجيل الدخول',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            register = !register;
                            error = '';
                          }),
                          child: Text(register ? 'لديك حساب؟ تسجيل الدخول' : 'ليس لديك حساب؟ إنشاء حساب جديد'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildField(TextEditingController c, String label, IconData icon) => TextField(
        controller: c,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      );
}
