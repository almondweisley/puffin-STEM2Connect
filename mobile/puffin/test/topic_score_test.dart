import 'package:flutter_test/flutter_test.dart';
import 'package:puffin/features/courses/models/course.dart';
import 'package:puffin/features/practice/models/question.dart';
import 'package:puffin/features/practice/models/topic_score.dart';

const limits = Topic(id: 'limits', title: 'Limits');
const derivatives = Topic(id: 'derivatives', title: 'Derivatives');
const integrals = Topic(id: 'integrals', title: 'Integrals');

AnswerRecord answer(String topicId, double score, {int minutesAgo = 0}) => AnswerRecord(
    courseId: 'c1',
    questionId: 'q',
    topicId: topicId,
    score: score,
    answeredAt: DateTime(2026, 11, 1, 12).subtract(Duration(minutes: minutesAgo)),
);

void main() {
    test('keeps syllabus order and counts every answer', () {
        final scores = scoreTopics([limits, derivatives], [answer('derivatives', 1), answer('limits', 0.5)]);

        expect([for (final score in scores) score.topic.id], ['limits', 'derivatives']);
        expect(scores.first.answered, 1);
        expect(scores.first.average, 0.5);
    });

    test('a topic needs at least two answers before it can be weak', () {
        final scores = scoreTopics([limits], [answer('limits', 0)]);

        expect(scores.single.isWeak, isFalse);
    });

    test('a topic with a low average is weak', () {
        final scores = scoreTopics([limits], [answer('limits', 0), answer('limits', 1, minutesAgo: 1)]);

        expect(scores.single.average, 0.5);
        expect(scores.single.isWeak, isTrue);
    });

    test('only recent answers count, so a topic stops being weak once the student improves', () {
        final answers = [
            for (var i = 0; i < 10; i++) answer('limits', 0, minutesAgo: 100 + i),
            for (var i = 0; i < TopicScore.recentAnswers; i++) answer('limits', 1, minutesAgo: i),
        ];

        final score = scoreTopics([limits], answers).single;

        expect(score.answered, 20);
        expect(score.average, 1);
        expect(score.isWeak, isFalse);
    });

    test('weakTopics lists only weak topics, weakest first', () {
        final scores = scoreTopics([limits, derivatives, integrals], [
            answer('limits', 0.5),
            answer('limits', 0.5),
            answer('derivatives', 1),
            answer('derivatives', 1),
            answer('integrals', 0),
            answer('integrals', 0.2),
        ]);

        expect([for (final score in weakTopics(scores)) score.topic.id], ['integrals', 'limits']);
    });
}
