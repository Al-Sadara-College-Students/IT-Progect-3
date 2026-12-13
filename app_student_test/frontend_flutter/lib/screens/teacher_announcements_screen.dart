import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../core/app_constants.dart';
import '../models/academic_models.dart';
import '../services/django_api_service.dart';

class TeacherAnnouncementsScreen extends StatefulWidget {
  final DjangoApiService api;

  const TeacherAnnouncementsScreen({super.key, required this.api});

  @override
  State<TeacherAnnouncementsScreen> createState() => _TeacherAnnouncementsScreenState();
}

class _TeacherAnnouncementsScreenState extends State<TeacherAnnouncementsScreen> {
  final _message = TextEditingController();
  List<Map<String, dynamic>> _sections = [];
  List<GeneralAnnouncement> _announcements = [];
  final Set<String> _selectedSections = {};
  List<PlatformFile> _files = [];
  String? _error;
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait([
        widget.api.fetchTeacherSections(),
        widget.api.fetchTeacherAnnouncements(),
      ]);
      if (!mounted) return;
      setState(() {
        _sections = values[0] as List<Map<String, dynamic>>;
        _announcements = values[1] as List<GeneralAnnouncement>;
        final available = _sections.map(_sectionFromMap).whereType<SectionTarget>().map((section) => section.key).toSet();
        _selectedSections.removeWhere((key) => !available.contains(key));
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  SectionTarget? _sectionFromMap(Map<String, dynamic> item) {
    final department = item['department']?.toString() ?? '';
    final level = item['academic_level']?.toString() ?? '';
    if (department.isEmpty || level.isEmpty) return null;
    return SectionTarget(department: department, academicLevel: level);
  }

  List<SectionTarget> get _targets => _sections
      .map(_sectionFromMap)
      .whereType<SectionTarget>()
      .where((section) => _selectedSections.contains(section.key))
      .toList();

  Future<void> _pickAttachments() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'doc', 'docx', 'ppt', 'pptx', 'png', 'jpg', 'jpeg'],
        withData: true,
        allowMultiple: true,
      );
      if (result == null) return;
      if (result.files.length > 5) {
        _showMessage('يمكن إرفاق خمسة ملفات كحد أقصى.');
        return;
      }
      if (result.files.any((file) => file.bytes == null || file.size > 10 * 1024 * 1024)) {
        _showMessage('كل مرفق يجب أن يقل حجمه عن 10 ميغابايت.');
        return;
      }
      setState(() => _files = result.files);
    } catch (error) {
      _showMessage('تعذر اختيار المرفقات: $error');
    }
  }

  Future<void> _send() async {
    if (_message.text.trim().isEmpty || _targets.isEmpty) {
      _showMessage('اكتب الرسالة وحدد قسماً واحداً على الأقل.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final attachments = _files.map((file) => http.MultipartFile.fromBytes(
            'attachments',
            file.bytes as Uint8List,
            filename: file.name,
          )).toList();
      await widget.api.createTeacherAnnouncement(
        message: _message.text.trim(),
        targetSections: _targets,
        attachments: attachments,
      );
      _message.clear();
      setState(() {
        _files = [];
        _selectedSections.clear();
      });
      await _load();
      _showMessage('تم إرسال الرسالة وإشعار الطلاب المستهدفين.');
    } catch (error) {
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final allSelected = _sections.isNotEmpty && _selectedSections.length == _sections.length;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('الرسائل العامة والمرفقات', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: kDark)),
          const SizedBox(height: 8),
          const Text('تصل الرسالة ومرفقاتها فقط إلى الطلاب في الشعب المحددة.'),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(
                  controller: _message,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 5000,
                  decoration: const InputDecoration(labelText: 'نص الرسالة', border: OutlineInputBorder()),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: allSelected,
                  title: const Text('كل الأقسام التي أدرّسها'),
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: _sending
                      ? null
                      : (value) => setState(() {
                            _selectedSections
                              ..clear()
                              ..addAll(value == true
                                  ? _sections.map((item) => _sectionFromMap(item)?.key).whereType<String>()
                                  : const <String>[]);
                          }),
                ),
                ..._sections.map((item) {
                  final section = _sectionFromMap(item);
                  if (section == null) return const SizedBox.shrink();
                  return CheckboxListTile(
                    contentPadding: const EdgeInsetsDirectional.only(start: 18),
                    value: _selectedSections.contains(section.key),
                    title: Text(section.label),
                    controlAffinity: ListTileControlAffinity.leading,
                    onChanged: _sending
                        ? null
                        : (value) => setState(() {
                              if (value == true) {
                                _selectedSections.add(section.key);
                              } else {
                                _selectedSections.remove(section.key);
                              }
                            }),
                  );
                }),
                OutlinedButton.icon(
                  onPressed: _sending ? null : _pickAttachments,
                  icon: const Icon(Icons.attach_file),
                  label: Text(_files.isEmpty ? 'إضافة مرفقات (حتى 5 ملفات)' : 'تغيير المرفقات (${_files.length})'),
                ),
                if (_files.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    children: _files.map((file) => Chip(
                          avatar: const Icon(Icons.insert_drive_file_outlined, size: 18),
                          label: Text(file.name),
                          onDeleted: _sending ? null : () => setState(() => _files.remove(file)),
                        )).toList(),
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send),
                  label: const Text('إرسال إلى الأقسام المحددة'),
                ),
              ]),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          if (_loading || _sending) const LinearProgressIndicator(),
          const SizedBox(height: 16),
          const Text('الرسائل المرسلة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          ..._announcements.map((announcement) => Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.campaign_outlined, color: kPurple),
                  title: Text(announcement.message.split('\n').first),
                  subtitle: Text('${announcement.createdAt ?? ''} • ${announcement.targets.map((section) => section.label).join('، ')}'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(announcement.message),
                    ),
                    ...announcement.attachments.map((file) => ListTile(
                          leading: const Icon(Icons.attach_file),
                          title: Text(file.name),
                          subtitle: Text('${(file.size / 1024).ceil()} KB'),
                        )),
                  ],
                ),
              )),
          if (!_loading && _announcements.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('لم ترسل رسائل بعد.', textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }
}
