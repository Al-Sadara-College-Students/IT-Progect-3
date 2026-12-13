import 'package:flutter/material.dart';

const Color kPurple = Color(0xFF6750A4);
const Color kDark = Color(0xFF211B35);
const Color kBg = Color(0xFFF6F5FA);
const String kBoxName = 'university_portal_cache';

// غيّر الرابط حسب بيئة التشغيل:
// - للويب أو سطح المكتب: http://127.0.0.1:8000
// - لمحاكي أندرويد Android Emulator: http://10.0.2.2:8000
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8000',
);

const Map<String, Map<String, List<String>>> kAcademicOptions = {
  'الكلية الطبية': {
    'قسم الطب العام': ['الطب والجراحة'],
    'قسم التمريض': ['التمريض العام', 'تمريض الأطفال', 'تمريض العناية المركزة'],
    'قسم الصيدلة': ['الصيدلة العامة', 'الصيدلة الإكلينيكية'],
  },
  'الكلية التقنية': {
    'قسم هندسة البرمجيات': ['هندسة البرمجيات', 'علوم الحاسوب', 'ذكاء اصطناعي'],
    'قسم الشبكات': ['شبكات الحاسوب', 'الأمن السيبراني', 'تقنية الاتصالات'],
    'قسم تكنولوجيا المعلومات': ['تقنية المعلومات', 'نظم المعلومات', 'تطوير التطبيقات'],
  },
  'كلية العلوم الإدارية': {
    'قسم إدارة الأعمال': ['إدارة الأعمال', 'التسويق', 'إدارة الموارد البشرية'],
    'قسم المحاسبة': ['المحاسبة', 'المراجعة والتدقيق', 'المالية والمصرفية'],
  },
  'كلية العلوم والآداب': {
    'قسم اللغات': ['اللغة العربية', 'اللغة الإنجليزية', 'الترجمة'],
    'قسم العلوم': ['الرياضيات', 'الفيزياء', 'الكيمياء'],
  },
};

String formatArabicMonth(String monthKey) {
  const months = {
    '01': 'يناير',
    '02': 'فبراير',
    '03': 'مارس',
    '04': 'أبريل',
    '05': 'مايو',
    '06': 'يونيو',
    '07': 'يوليو',
    '08': 'أغسطس',
    '09': 'سبتمبر',
    '10': 'أكتوبر',
    '11': 'نوفمبر',
    '12': 'ديسمبر',
  };
  if (monthKey.length < 7) return monthKey;
  final year = monthKey.substring(0, 4);
  final month = months[monthKey.substring(5, 7)] ?? monthKey.substring(5, 7);
  return '$month $year';
}
