import 'package:flutter/material.dart';

import '../core/app_constants.dart';
import '../core/platform_helper.dart';
import '../models/academic_models.dart';
import '../services/django_api_service.dart';

class StudentAcademicInboxScreen extends StatefulWidget {
  final DjangoApiService api;

  const StudentAcademicInboxScreen({super.key, required this.api});

  @override
  State<StudentAcademicInboxScreen> createState() =>
      _StudentAcademicInboxScreenState();
}

class _StudentAcademicInboxScreenState
    extends State<StudentAcademicInboxScreen> {
  String _tab = 'الاختبارات';
  List<MockExam> _exams = [];
  List<GeneralAnnouncement> _announcements = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait([
        widget.api.fetchStudentMockExams(),
        widget.api.fetchStudentAnnouncements(),
      ]);
      if (!mounted) return;
      setState(() {
        _exams = values[0] as List<MockExam>;
        _announcements = values[1] as List<GeneralAnnouncement>;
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

  Future<void> _openExam(MockExam exam) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('اختبار تجريبي • ${exam.courseName}'),
        content: Text(
          '${exam.description}\n\n'
          '${exam.chapterStart == null ? '' : 'نطاق الفصول: ${exam.chapterStart} إلى ${exam.chapterEnd}\n'}'
          'عدد الأسئلة: ${exam.questionCount}\n'
          'ستظهر الأسئلة والخيارات فقط أثناء الحل.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('لاحقاً')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('بدء الاختبار')),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      final data = await widget.api.startStudentMockExam(exam.id);
      final attempt = Map<String, dynamic>.from(data['attempt'] as Map);
      final questions = (data['questions'] as List? ?? [])
          .map((item) =>
              MockExamQuestion.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
      if (!mounted) return;
      final submitted = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => MockExamTakingScreen(
            api: widget.api,
            attemptId: int.parse(attempt['id'].toString()),
            courseName: exam.courseName,
            questions: questions,
          ),
        ),
      );
      if (submitted == true) await _load();
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _download(
    GeneralAnnouncement announcement,
    AnnouncementAttachment attachment,
  ) async {
    try {
      final bytes = await widget.api
          .downloadAnnouncementAttachment(announcement.id, attachment.id);
      await savePrivateDocument(bytes, attachment.name);
      _showMessage('تم تنزيل المرفق.');
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final examsTab = _tab == 'الاختبارات';
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('الاختبارات والرسائل',
              style: TextStyle(
                  fontSize: 25, fontWeight: FontWeight.bold, color: kDark)),
          const SizedBox(height: 14),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                  value: 'الاختبارات',
                  icon: Icon(Icons.quiz_outlined),
                  label: Text('الاختبارات')),
              ButtonSegment(
                  value: 'الرسائل',
                  icon: Icon(Icons.campaign_outlined),
                  label: Text('الرسائل')),
            ],
            selected: {_tab},
            onSelectionChanged: (selection) =>
                setState(() => _tab = selection.first),
          ),
          if (_loading)
            const Padding(
                padding: EdgeInsets.only(top: 18),
                child: LinearProgressIndicator()),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          if (examsTab) ...[
            const SizedBox(height: 12),
            ..._exams.map((exam) => Card(
                  color: const Color(0xFFF2EDFF),
                  child: ListTile(
                    leading: const CircleAvatar(
                        backgroundColor: Colors.white,
                        child: Icon(Icons.quiz, color: kPurple)),
                    title: Text(exam.courseName,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      '${exam.description}\n'
                      '${exam.chapterStart == null ? '' : 'الفصول ${exam.chapterStart} إلى ${exam.chapterEnd} • '}'
                      '${exam.questionCount} سؤال • ${exam.courseCode}'
                      '${exam.isDemo ? '\nبيانات عرض تجريبية' : ''}',
                    ),
                    trailing: Icon(
                      exam.isDemo
                          ? Icons.science_outlined
                          : Icons.arrow_forward_ios,
                      size: 16,
                    ),
                    onTap: exam.isDemo
                        ? () => _showMessage(
                              'هذا اختبار عرض فقط. أضف اختباراً حقيقياً في قاعدة البيانات لبدئه.',
                            )
                        : () => _openExam(exam),
                  ),
                )),
            if (!_loading && _exams.isEmpty)
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text('لا توجد اختبارات تجريبية متاحة لشعبتك حالياً.',
                    textAlign: TextAlign.center),
              ),
          ] else ...[
            const SizedBox(height: 12),
            ..._announcements.map((announcement) => Card(
                  child: ExpansionTile(
                    leading:
                        const Icon(Icons.campaign_outlined, color: kPurple),
                    title: Text(announcement.message.split('\n').first),
                    subtitle: Text(
                        '${announcement.teacherName} • ${announcement.createdAt ?? ''}'),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(announcement.message),
                        ),
                      ),
                      ...announcement.attachments.map((attachment) => ListTile(
                            leading: const Icon(Icons.attach_file),
                            title: Text(attachment.name),
                            subtitle:
                                Text('${(attachment.size / 1024).ceil()} KB'),
                            trailing: IconButton(
                              onPressed: () =>
                                  _download(announcement, attachment),
                              tooltip: 'تنزيل المرفق',
                              icon: const Icon(Icons.download_outlined),
                            ),
                          )),
                    ],
                  ),
                )),
            if (!_loading && _announcements.isEmpty)
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text('لا توجد رسائل عامة موجهة إلى شعبتك.',
                    textAlign: TextAlign.center),
              ),
          ],
        ],
      ),
    );
  }
}

class MockExamTakingScreen extends StatefulWidget {
  final DjangoApiService api;
  final int attemptId;
  final String courseName;
  final List<MockExamQuestion> questions;

  const MockExamTakingScreen({
    super.key,
    required this.api,
    required this.attemptId,
    required this.courseName,
    required this.questions,
  });

  @override
  State<MockExamTakingScreen> createState() => _MockExamTakingScreenState();
}

class _MockExamTakingScreenState extends State<MockExamTakingScreen> {
  final Map<int, String> _answers = {};
  final Set<int> _markedForLater = {};
  int _index = 0;
  bool _submitting = false;
  String? _error;

  MockExamQuestion? get _current =>
      widget.questions.isEmpty ? null : widget.questions[_index];

  Future<void> _goNext() async {
    if (_index < widget.questions.length - 1) {
      setState(() => _index++);
      return;
    }
    await _submit();
  }

  Future<void> _goPrevious() async {
    if (_index > 0) setState(() => _index--);
  }

  Future<void> _markAndContinue() async {
    final question = _current;
    if (question == null) return;
    setState(() => _markedForLater.add(question.id));
    for (var offset = 1; offset < widget.questions.length; offset++) {
      final candidateIndex = (_index + offset) % widget.questions.length;
      final candidate = widget.questions[candidateIndex];
      if (!_markedForLater.contains(candidate.id)) {
        setState(() => _index = candidateIndex);
        return;
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'تم وضع علامة للمراجعة؛ لا توجد أسئلة أخرى غير مؤشرة. استخدم السابق أو التالي للمراجعة.',
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final unanswered = widget.questions
        .where((question) => !_answers.containsKey(question.id))
        .length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسليم الاختبار؟'),
        content: Text(unanswered == 0
            ? 'هل تريد تسليم إجاباتك الآن؟'
            : 'لديك $unanswered سؤال دون إجابة. سيتم احتسابها كإجابات غير صحيحة.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('مراجعة')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('تسليم')),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result =
          await widget.api.submitStudentMockExam(widget.attemptId, _answers);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement<bool, bool>(
        MaterialPageRoute(
            builder: (_) => MockExamResultScreen(
                courseName: widget.courseName, result: result)),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final question = _current;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.courseName,
            style: const TextStyle(color: kDark, fontWeight: FontWeight.bold)),
        automaticallyImplyLeading: !_submitting,
      ),
      body: question == null
          ? const Center(child: Text('لا يحتوي الاختبار على أسئلة.'))
          : Column(
              children: [
                LinearProgressIndicator(
                    value: (_index + 1) / widget.questions.length,
                    minHeight: 5),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(22),
                    children: [
                      Row(
                        children: [
                          Text(
                              'السؤال ${_index + 1} من ${widget.questions.length}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, color: kPurple)),
                          const Spacer(),
                          if (_markedForLater.contains(question.id))
                            const Chip(
                                avatar: Icon(Icons.bookmark, size: 18),
                                label: Text('للمراجعة')),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(question.text,
                          style: const TextStyle(
                              fontSize: 21,
                              height: 1.5,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 16),
                      ...question.options.map((option) {
                        final key = option['key']?.toString() ?? '';
                        return Card(
                          child: RadioListTile<String>(
                            value: key,
                            groupValue: _answers[question.id],
                            title: Text(option['text']?.toString() ?? ''),
                            onChanged: _submitting
                                ? null
                                : (value) {
                                    if (value != null) {
                                      setState(() {
                                        _answers[question.id] = value;
                                        _markedForLater.remove(question.id);
                                      });
                                    }
                                  },
                          ),
                        );
                      }),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(_error!,
                              style: const TextStyle(color: Colors.red)),
                        ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed:
                              _index == 0 || _submitting ? null : _goPrevious,
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('السؤال السابق'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _submitting ? null : _markAndContinue,
                          icon: const Icon(Icons.bookmark_add_outlined),
                          label: const Text('الرجوع له لاحقاً'),
                        ),
                        FilledButton.icon(
                          onPressed: _submitting ? null : _goNext,
                          icon: Icon(_index == widget.questions.length - 1
                              ? Icons.check
                              : Icons.arrow_forward),
                          label: Text(_index == widget.questions.length - 1
                              ? 'إنهاء وتسليم'
                              : 'السؤال التالي'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class MockExamResultScreen extends StatelessWidget {
  final String courseName;
  final Map<String, dynamic> result;

  const MockExamResultScreen(
      {super.key, required this.courseName, required this.result});

  @override
  Widget build(BuildContext context) {
    final review = (result['review'] as List? ?? [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text('نتيجة الاختبار • $courseName')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            color: const Color(0xFFEDE7F6),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(children: [
                const Icon(Icons.emoji_events_outlined,
                    size: 42, color: kPurple),
                const SizedBox(height: 8),
                Text('${result['score']} / ${result['question_count']}',
                    style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.bold,
                        color: kPurple)),
                Text('النسبة: ${result['percentage']}%'),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          ...review.map((item) {
            final correct = item['is_correct'] == true;
            final selected = item['your_answer']?.toString() ?? '';
            final answer = item['correct_answer']?.toString() ?? '';
            final options = (item['options'] as List? ?? [])
                .map((option) => Map<String, dynamic>.from(option as Map))
                .toList();
            String optionText(String key) {
              for (final option in options) {
                if (option['key']?.toString() == key) {
                  return option['text']?.toString() ?? key;
                }
              }
              return key;
            }

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Icon(correct ? Icons.check_circle : Icons.cancel,
                            color: correct ? Colors.green : Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(item['question_text']?.toString() ?? '',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold))),
                      ]),
                      const SizedBox(height: 8),
                      Text(
                          'إجابتك: ${selected.isEmpty ? 'دون إجابة' : optionText(selected)}'),
                      Text('الإجابة الصحيحة: ${optionText(answer)}',
                          style: const TextStyle(color: Colors.green)),
                    ]),
              ),
            );
          }),
          FilledButton(
              onPressed: () =>
                  Navigator.popUntil(context, (route) => route.isFirst),
              child: const Text('العودة إلى الاختبارات')),
        ],
      ),
    );
  }
}
