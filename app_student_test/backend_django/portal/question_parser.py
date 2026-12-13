import re
import unicodedata
import zipfile

from docx import Document
from docx.opc.exceptions import PackageNotFoundError
from pypdf import PdfReader
from pypdf.errors import FileNotDecryptedError, PdfReadError


class QuestionDocumentError(ValueError):
    pass


_QUESTION_LINE = re.compile(
    r'^\s*(?:(?:س(?:ؤال)?|Q(?:uestion)?)\s*)?(\d+)\s*[\.\)\-:]\s*(.+?)\s*$',
    re.IGNORECASE,
)
_OPTION_LINE = re.compile(r'^\s*(?:\(([A-Da-dأابجد])\)|([A-Da-dأابجد])\s*[\)\.\-:])\s*(.+?)\s*$')
_ANSWER_LINE = re.compile(
    r'^\s*(?:الإجابة(?:\s+الصحيحة)?|الاجابة(?:\s+الصحيحة)?|Answer|Correct answer|الحل)\s*[:：\-]\s*(.+?)\s*$',
    re.IGNORECASE,
)
_ANSWER_KEY = re.compile(r'^\s*([A-Da-dأبجد])(?:\s*[\)\.\-:])?(?:\s|$)')
_ARABIC_KEYS = {'أ': 'A', 'ا': 'A', 'ب': 'B', 'ج': 'C', 'د': 'D'}
_TRUE_VALUES = {'صح', 'صحيح', 'صحيحة', 'true', 't', 'yes'}
_FALSE_VALUES = {'خطا', 'خطاء', 'خاطئ', 'خاطئة', 'غلط', 'false', 'f', 'no'}
_TRUE_FALSE_OPTIONS = [
    {'key': 'TRUE', 'text': 'صح'},
    {'key': 'FALSE', 'text': 'خطأ'},
]
_MAX_QUESTIONS = 200


def _read_pdf(upload):
    try:
        reader = PdfReader(upload, strict=False)
        if reader.is_encrypted and not reader.decrypt(''):
            raise QuestionDocumentError('ملف PDF محمي بكلمة مرور ولا يمكن قراءته.')
        return '\n'.join(page.extract_text() or '' for page in reader.pages)
    except (PdfReadError, FileNotDecryptedError, OSError, ValueError) as error:
        if isinstance(error, QuestionDocumentError):
            raise
        raise QuestionDocumentError('تعذر قراءة ملف PDF؛ تحقق من سلامة الملف.') from error


def _read_docx(upload):
    try:
        document = Document(upload)
    except (PackageNotFoundError, zipfile.BadZipFile, KeyError, OSError, ValueError) as error:
        raise QuestionDocumentError('تعذر قراءة ملف Word؛ ارفع ملف DOCX صالحاً.') from error
    content = [paragraph.text for paragraph in document.paragraphs]
    for table in document.tables:
        content.extend('\t'.join(cell.text for cell in row.cells) for row in table.rows)
    return '\n'.join(content)


def _normalize(value):
    value = unicodedata.normalize('NFKC', value).casefold().strip()
    value = re.sub(r'[\u064B-\u065F\u0670]', '', value)
    value = value.replace('أ', 'ا').replace('إ', 'ا').replace('آ', 'ا')
    return re.sub(r'\s+', ' ', value).strip(' \t\r\n.،,;؛:')


def _normalize_key(value):
    key = value.strip().upper()
    return _ARABIC_KEYS.get(key, key)


def _boolean_answer(value):
    normalized = _normalize(value)
    if normalized in _TRUE_VALUES:
        return 'TRUE'
    if normalized in _FALSE_VALUES:
        return 'FALSE'
    return None


def _resolve_answer(answer, options):
    boolean = _boolean_answer(answer)
    if boolean is not None:
        return boolean, MockQuestionType.TRUE_FALSE

    match = _ANSWER_KEY.match(answer)
    if match:
        key = _normalize_key(match.group(1))
        if any(option['key'] == key for option in options):
            return key, MockQuestionType.MULTIPLE_CHOICE

    normalized_answer = _normalize(answer)
    for option in options:
        if _normalize(option['text']) == normalized_answer:
            return option['key'], MockQuestionType.MULTIPLE_CHOICE
    raise QuestionDocumentError('الإجابة الصحيحة يجب أن تطابق مفتاح خيار أو نصه.')


class MockQuestionType:
    MULTIPLE_CHOICE = 'mcq'
    TRUE_FALSE = 'true_false'


def parse_questions(text):
    questions = []
    current = None

    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line:
            continue

        question_match = _QUESTION_LINE.match(line)
        if question_match:
            current = {
                'question_text': question_match.group(2).strip(),
                'options': [],
                'answer_text': None,
                'last_part': 'question',
            }
            questions.append(current)
            if len(questions) > _MAX_QUESTIONS:
                raise QuestionDocumentError(f'الحد الأقصى للاختبار هو {_MAX_QUESTIONS} سؤالاً.')
            continue

        option_match = _OPTION_LINE.match(line)
        if option_match:
            if current is None or current['answer_text'] is not None:
                raise QuestionDocumentError('وجد خيار إجابة خارج موضع السؤال.')
            key = _normalize_key(option_match.group(1) or option_match.group(2))
            if any(option['key'] == key for option in current['options']):
                raise QuestionDocumentError('تكرر مفتاح أحد الخيارات في السؤال.')
            current['options'].append({'key': key, 'text': option_match.group(3).strip()})
            current['last_part'] = 'option'
            continue

        answer_match = _ANSWER_LINE.match(line)
        if answer_match:
            if current is None:
                raise QuestionDocumentError('وجدت إجابة قبل السؤال.')
            if current['answer_text'] is not None:
                raise QuestionDocumentError('توجد أكثر من إجابة محددة للسؤال نفسه.')
            current['answer_text'] = answer_match.group(1).strip()
            current['last_part'] = 'answer'
            continue

        if current is None:
            continue
        if current['last_part'] == 'option' and current['options']:
            current['options'][-1]['text'] += f' {line}'
        elif current['last_part'] == 'answer':
            current['answer_text'] += f' {line}'
        else:
            current['question_text'] += f' {line}'

    if not questions:
        raise QuestionDocumentError('لم يتم العثور على أسئلة مرقمة في الملف.')

    parsed = []
    for position, question in enumerate(questions, start=1):
        question_text = question['question_text'].strip()
        answer_text = question['answer_text']
        options = question['options']
        if not question_text or not answer_text:
            raise QuestionDocumentError(f'السؤال {position} لا يحتوي على نص أو إجابة صحيحة محددة.')

        if options:
            if len(options) < 2:
                raise QuestionDocumentError(f'السؤال {position} يحتاج إلى خيارين على الأقل.')
            correct_answer, question_type = _resolve_answer(answer_text, options)
            boolean_options = [_boolean_answer(option['text']) for option in options]
            if len(options) == 2 and set(boolean_options) == {'TRUE', 'FALSE'}:
                if question_type == MockQuestionType.MULTIPLE_CHOICE:
                    correct_answer = _boolean_answer(
                        next(option['text'] for option in options if option['key'] == correct_answer)
                    )
                question_type = MockQuestionType.TRUE_FALSE
                options = _TRUE_FALSE_OPTIONS
            elif question_type == MockQuestionType.TRUE_FALSE:
                raise QuestionDocumentError(
                    f'إجابة السؤال {position} صح/خطأ لكن خياراته ليست صح وخطأ.'
                )
        else:
            correct_answer = _boolean_answer(answer_text)
            if correct_answer is None:
                raise QuestionDocumentError(
                    f'السؤال {position} بلا خيارات، لذا يجب أن تكون إجابته صح أو خطأ.'
                )
            question_type = MockQuestionType.TRUE_FALSE
            options = _TRUE_FALSE_OPTIONS

        parsed.append({
            'position': position,
            'question_type': question_type,
            'question_text': question_text,
            'options': options,
            'correct_answer': correct_answer,
        })
    return parsed


def extract_questions(upload, filename):
    extension = filename.rsplit('.', 1)[-1].lower() if '.' in filename else ''
    if extension == 'pdf':
        text = _read_pdf(upload)
    elif extension == 'docx':
        text = _read_docx(upload)
    else:
        raise QuestionDocumentError('صيغة الملف غير مدعومة؛ استخدم PDF أو DOCX.')

    if not text.strip():
        raise QuestionDocumentError(
            'لم يُستخرج نص من الملف. ملفات PDF المصورة تحتاج إلى OCR قبل رفعها.'
        )
    return parse_questions(text)
