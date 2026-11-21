//Offline behaviour: the sync queue, and practice without a connection

import 'package:flutter_test/flutter_test.dart';
import 'package:puffin/core/api/endpoints.dart';
import 'package:puffin/core/storage/local_db.dart';
import 'package:puffin/core/storage/sync_service.dart';
import 'package:puffin/features/practice/data/practice_repository.dart';
import 'package:puffin/features/practice/models/question.dart';

import 'helpers.dart';

void main() {
    late LocalDb db;

    setUpAll(() async => db = await openTestDb());
    setUp(() => clearTestDb(db));

    Future<void> queue(String path) => db.add(Boxes.outbox, {'path': path, 'body': {}});

    group('SyncService', () {
        test('sends queued changes in order and empties the queue', () async {
            final api = FakeApi(onPost: (path, data) => {});
            await queue('/a/');
            await queue('/b/');

            expect(await SyncService(api, db).flush(), 0);
            expect(api.posted, ['/a/', '/b/']);
        });

        test('keeps everything while offline', () async {
            final api = FakeApi();
            await queue('/a/');
            await queue('/b/');

            expect(await SyncService(api, db).flush(), 2);
            expect(api.posted, ['/a/']);//Stops at the first failure
        });

        test('drops a change the server refuses and carries on', () async {
            final api = FakeApi(onPost: (path, data) => path == '/bad/' ? throw refused(path, 400) : {});
            await queue('/bad/');
            await queue('/good/');

            expect(await SyncService(api, db).flush(), 0);
            expect(api.posted, ['/bad/', '/good/']);
        });

        test('keeps a change when the server has a temporary error', () async {
            final api = FakeApi(onPost: (path, data) => throw refused(path, 503));
            await queue('/a/');

            expect(await SyncService(api, db).flush(), 1);
        });
    });

    group('PracticeRepository', () {
        //What POST /api/courses/{id}/practice/generate/ sends back
        Map<String, dynamic> generated(List<int> ids) => {
            'questions': [
                for (final id in ids) {'id': id, 'topic': 7, 'text': 'Q$id', 'max_marks': 2, 'created_at': '2026-11-21T08:00:00Z'},
            ],
        };

        AnswerRecord answer(String questionId) => AnswerRecord(
            courseId: 'c1',
            questionId: questionId,
            topicId: '7',
            score: 1,
            answeredAt: DateTime(2026, 11, 21),
        );

        test('asks for questions on one topic, and offline falls back to saved ones not yet answered', () async {
            Object? sent;
            final api = FakeApi(onPost: (path, data) {
                sent = data;
                return generated([1, 2]);
            });
            final repo = PracticeRepository(api, db);
            final questions = await repo.quiz('c1', topicId: '7');

            expect(api.posted, [Endpoints.practiceQuestions('c1')]);
            expect(sent, {'topic': 7, 'count': 5});
            expect([for (final question in questions) question.maxMarks], [2, 2]);

            await repo.recordAnswer(answer('1'));
            api.onPost = null;//Now offline
            final offlineQuiz = await repo.quiz('c1', topicId: '7');

            expect([for (final question in offlineQuiz) question.id], ['2']);
        });

        test('reports the connection error when nothing is saved', () async {
            final repo = PracticeRepository(FakeApi(), db);

            expect(repo.quiz('c1', topicId: '7'), throwsA(isA<Exception>()));
        });

        test('marks an answer on the server, and the marked question becomes a flashcard', () async {
            final api = FakeApi(onPost: (path, data) => path == Endpoints.practiceQuestions('c1')
                ? generated([1])
                : {
                    'id': 5,
                    'question': 1,
                    'marks_awarded': 1,
                    'max_marks': 2,
                    'feedback': 'You factored but did not cancel.',
                    'marking_guide': 'Factor the top, cancel, then substitute x = 2.',
                    'created_at': '2026-11-21T08:05:00Z',
                });
            final repo = PracticeRepository(api, db);
            final question = (await repo.quiz('c1', topicId: '7')).single;
            expect(await repo.flashcards('c1'), isEmpty);

            final result = await repo.mark('c1', question, 'Factor it');

            expect(api.posted.last, Endpoints.answerQuestion('1'));
            expect(result.score, 0.5);
            expect('${result.marks} of ${result.maxMarks}', '1 of 2');
            final card = (await repo.flashcards('c1')).single;
            expect(card.front, 'Q1');
            expect(card.back, 'Factor the top, cancel, then substitute x = 2.');
        });

        test('keeps answers on the phone without queuing them, since the server recorded them when marking', () async {
            final repo = PracticeRepository(FakeApi(), db);

            await repo.recordAnswer(answer('1'));

            expect(repo.answers('c1').single.topicId, '7');
            expect(repo.answers('other'), isEmpty);
            expect(db.box(Boxes.outbox).isEmpty, isTrue);
        });
    });
}
