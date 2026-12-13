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

Future<void> downloadJsonBackup(
    BuildContext context, String jsonContent) async {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('التصدير المباشر متاح حالياً على نسخة الويب')),
  );
}

void printRegistrationHtml(Map<String, dynamic> student) {}
