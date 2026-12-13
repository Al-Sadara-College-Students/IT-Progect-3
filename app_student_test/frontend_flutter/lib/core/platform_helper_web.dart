// ignore: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';

Future<void> saveAttendanceCsv(Uint8List bytes) async {
  await FileSaver.instance.saveFile(
    name: 'attendance-report-${DateTime.now().millisecondsSinceEpoch}',
    bytes: bytes,
    ext: 'csv',
    mimeType: MimeType.csv,
  );
}

Future<void> savePrivateDocument(Uint8List bytes, String filename) async {
  final extension =
      filename.contains('.') ? filename.split('.').last.toLowerCase() : '';
  final name = filename.contains('.')
      ? filename.substring(0, filename.lastIndexOf('.'))
      : filename;
  final mimeType = switch (extension) {
    'pdf' => MimeType.pdf,
    'docx' => MimeType.microsoftWord,
    'png' => MimeType.png,
    _ => MimeType.other,
  };
  await FileSaver.instance.saveFile(
    name: name,
    bytes: bytes,
    ext: extension,
    mimeType: mimeType,
  );
}

String _escapeHtml(Object? value) => (value ?? '')
    .toString()
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

Future<void> downloadJsonBackup(
    BuildContext context, String jsonContent) async {
  final blob = html.Blob([utf8.encode(jsonContent)], 'application/json');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final anchor = html.AnchorElement(href: url)
    ..download =
        'university-backup-${DateTime.now().millisecondsSinceEpoch}.json';
  anchor.click();
  html.Url.revokeObjectUrl(url);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تنزيل نسخة احتياطية من البيانات')),
    );
  }
}

void printRegistrationHtml(Map<String, dynamic> student) {
  final image = student['profile_image_base64'];
  final imageHtml = image is String && image.isNotEmpty
      ? '<img src="data:image/jpeg;base64,${_escapeHtml(image)}" style="width:110px;height:110px;border-radius:50%;object-fit:cover" />'
      : '';
  final htmlDocument = '''
<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="UTF-8">
<title>استمارة التسجيل الجامعي</title>
<style>
body{font-family:Arial,sans-serif;padding:30px;color:#211B35}
.box{max-width:800px;margin:auto;border:2px solid #6750A4;padding:28px}
h1{text-align:center;color:#6750A4}.row{display:flex;border-bottom:1px solid #ddd;padding:10px}
.label{width:220px;font-weight:bold}.photo{text-align:center;margin:10px}
</style>
</head>
<body>
<div class="box">
<h1>استمارة التسجيل الجامعي</h1>
<div class="photo">$imageHtml</div>
<div class="row"><span class="label">الرقم الجامعي:</span><span>${_escapeHtml(student['student_number'])}</span></div>
<div class="row"><span class="label">الاسم الكامل:</span><span>${_escapeHtml(student['full_name'])}</span></div>
<div class="row"><span class="label">الرقم الوطني / الهوية:</span><span>${_escapeHtml(student['national_id'])}</span></div>
<div class="row"><span class="label">تاريخ الميلاد:</span><span>${_escapeHtml(student['birth_date'])}</span></div>
<div class="row"><span class="label">الجنس:</span><span>${_escapeHtml(student['gender'])}</span></div>
<div class="row"><span class="label">البريد الإلكتروني:</span><span>${_escapeHtml(student['email'])}</span></div>
<div class="row"><span class="label">رقم الهاتف:</span><span>${_escapeHtml(student['phone'])}</span></div>
<div class="row"><span class="label">العنوان:</span><span>${_escapeHtml(student['address'])}</span></div>
<div class="row"><span class="label">الكلية:</span><span>${_escapeHtml(student['college'])}</span></div>
<div class="row"><span class="label">القسم العلمي:</span><span>${_escapeHtml(student['department'])}</span></div>
<div class="row"><span class="label">التخصص:</span><span>${_escapeHtml(student['major'])}</span></div>
<div class="row"><span class="label">المستوى الدراسي:</span><span>${_escapeHtml(student['academic_level'])}</span></div>
</div>
</body>
</html>
''';
  final frame = html.IFrameElement()
    ..style.position = 'fixed'
    ..style.width = '1px'
    ..style.height = '1px'
    ..style.opacity = '0'
    ..srcdoc = htmlDocument;
  html.document.body!.append(frame);
  frame.onLoad.listen((_) {
    if (frame.contentWindow is html.Window) {
      (frame.contentWindow as html.Window).print();
    }
    Future<void>.delayed(const Duration(seconds: 2), () => frame.remove());
  });
}
