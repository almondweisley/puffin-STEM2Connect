import 'package:flutter_test/flutter_test.dart';
import 'package:puffin/core/utils/dates.dart';
import 'package:puffin/features/courses/models/course.dart';
import 'package:puffin/features/planner/models/study_plan.dart';
import 'package:puffin/features/practice/models/question.dart';
import 'package:puffin/features/tutor/models/chat_message.dart';

void main() {
    group('Course', () {
        //The unit as the backend sends it, with files from /documents/ and topics from /topics/ added
        final json = {
            'id': 12,
            'code': 'MAT 121',
            'name': 'Calculus I',
            'exam_date': '2026-11-28',
            'created_at': '2026-11-01T08:00:00Z',
            'files': [
                {'id': 3, 'course': 12, 'original_name': 'Outline.pdf', 'kind': 'outline', 'file_type': 'pdf', 'page_count': 2, 'status': 'ready', 'error_message': ''},
                {
                    'id': 4,
                    'course': 12,
                    'original_name': 'Paper 2025.pdf',
                    'kind': 'past_paper',
                    'page_count': 0,
                    'status': 'failed',
                    'error_message': 'This PDF is password-protected. Remove the password and upload it again.',
                },
            ],
            'topics': [
                {'id': 7, 'order': 1, 'title': 'Limits', 'description': 'Limits and continuity'},
            ],
        };

        test('reads the API format, turning numeric ids into strings', () {
            final course = Course.fromJson(json);

            expect(course.id, '12');
            expect(course.displayName, 'MAT 121 · Calculus I');
            expect(course.examDate, DateTime(2026, 11, 28));
            expect([for (final file in course.files) file.kind], [FileKind.outline, FileKind.pastPaper]);
            expect([for (final file in course.files) file.status], [FileStatus.ready, FileStatus.failed]);
            expect(course.files.last.error, startsWith('This PDF is password-protected.'));
            expect(course.topic('7')?.summary, 'Limits and continuity');
        });

        test('survives a save and load on the phone', () {
            final course = Course.fromJson(Course.fromJson(json).toJson());

            expect(course.toJson(), Course.fromJson(json).toJson());
        });
    });

    group('ChatMessage', () {
        //POST /api/courses/{id}/ask/ in hint mode
        final hintReply = {
            'mode': 'hint',
            'source': 'notes',
            'notice': null,
            'answer': ' Try factoring the top. ',
            'sources': [
                {'document_id': 3, 'document': 'Notes.pdf', 'page': 9, 'from_ocr': false},
            ],
        };

        test('a hint reply keeps the answer back, then adds it under the hint', () {
            final reply = ChatMessage.fromReply(hintReply, question: 'What is the limit?');

            expect(reply.hints, ['Try factoring the top.']);
            expect(reply.answerShown, isFalse);
            expect(reply.grounded, isTrue);
            expect(reply.sources.single.label, 'Notes.pdf · p. 9');

            final full = ChatMessage.fromReply({'mode': 'full', 'source': 'notes', 'answer': 'The limit is 4.', 'sources': []});
            final answered = reply.withAnswer(full);

            expect(answered.answerShown, isTrue);
            expect(answered.text, 'The limit is 4.');
            expect(answered.hints, reply.hints);
            expect(answered.question, 'What is the limit?');
        });

        test('a full answer from general knowledge shows straight away and is flagged', () {
            final reply = ChatMessage.fromReply({
                'mode': 'full',
                'source': 'general',
                'notice': 'This answer comes from general knowledge, not from your notes.',
                'answer': 'Yes.',
                'sources': [],
            });

            expect(reply.answerShown, isTrue);
            expect(reply.grounded, isFalse);
        });

        test('survives a save and load on the phone, question included', () {
            final reply = ChatMessage.fromReply(hintReply, question: 'What is the limit?');

            expect(ChatMessage.fromJson(reply.toJson()).toJson(), reply.toJson());
        });
    });

    test('StudyPlan reads the server format and survives a save on the phone', () {
        //GET /api/courses/12/plan/ has no course id in it
        final plan = StudyPlan.fromJson({
            'exam_date': '2026-11-28',
            'days_left': 26,
            'weeks_left': 4,
            'warning': null,
            'weeks': [
                {
                    'week': 1,
                    'start_date': '2026-11-02',
                    'end_date': '2026-11-08',
                    'kind': 'study',
                    'topics': [
                        {'id': 7, 'title': 'Limits'},
                        {'id': 8, 'title': 'Derivatives'},
                    ],
                },
                {'week': 2, 'start_date': '2026-11-09', 'end_date': '2026-11-15', 'kind': 'revision', 'topics': []},
            ],
        }, courseId: '12');

        expect(plan.courseId, '12');
        expect([for (final week in plan.weeks) week.kind], [WeekKind.study, WeekKind.revision]);
        expect([for (final item in plan.items) item.id], ['7', '8']);
        expect(plan.weeks.first.contains(DateTime(2026, 11, 8, 23)), isTrue);
        expect(plan.weeks.first.contains(DateTime(2026, 11, 9)), isFalse);
        expect(StudyPlan.fromJson(plan.toJson()).toJson(), plan.toJson());
    });

    test('Question reads the server format and survives a save on the phone with its marking guide', () {
        final question = Question.fromJson({'id': 4, 'topic': 7, 'text': 'Find the limit.', 'max_marks': 3, 'created_at': '2026-11-21T08:00:00Z'});

        expect(question.topicId, '7');
        expect(question.prompt, 'Find the limit.');
        expect(question.maxMarks, 3);
        expect(question.type, QuestionType.shortAnswer);

        final saved = Question.fromJson(question.withModelAnswer('Factor, cancel, substitute.').toJson());
        expect(saved.topicId, '7');
        expect(saved.maxMarks, 3);
        expect(saved.modelAnswer, 'Factor, cancel, substitute.');
    });

    test('MarkResult turns the marked attempt into a score', () {
        final result = MarkResult.fromJson({
            'id': 5,
            'question': 4,
            'marks_awarded': 2,
            'max_marks': 3,
            'feedback': 'Good, but no units.',
            'marking_guide': 'Factor, cancel, substitute.',
            'created_at': '2026-11-21T08:05:00Z',
        });

        expect(result.score, closeTo(2 / 3, 1e-9));
        expect(result.isCorrect, isTrue);
        expect(result.marks, 2);
        expect(result.markingGuide, 'Factor, cancel, substitute.');
    });

    test('Question reads multiple choice and short answer types', () {
        final choice = Question.fromJson({'id': 1, 'topic_id': 7, 'type': 'mcq', 'prompt': 'p', 'options': ['a', 'b'], 'correct_index': 1});
        final short = Question.fromJson({'id': 2, 'topic_id': 7, 'type': 'short', 'prompt': 'p', 'model_answer': 'm'});

        expect(choice.type, QuestionType.multipleChoice);
        expect(choice.correctIndex, 1);
        expect(short.type, QuestionType.shortAnswer);
        expect(Question.fromJson(short.toJson()).modelAnswer, 'm');
    });

    test('dates count whole days and format ranges', () {
        expect(daysUntil(DateTime(2026, 11, 28), now: DateTime(2026, 11, 1, 23, 59)), 27);
        expect(formatRange(DateTime(2026, 11, 3), DateTime(2026, 11, 9)), '3 – 9 Nov');
        expect(formatRange(DateTime(2026, 11, 28), DateTime(2026, 12, 4)), '28 Nov – 4 Dec');
        expect(toApiDate(DateTime(2026, 3, 7)), '2026-03-07');
    });
}
