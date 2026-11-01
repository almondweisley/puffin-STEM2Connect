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

    group('PracticeRepository offline', () {
        final questions = [
            {'id': 1, 'topic_id': 'limits', 'type': 'mcq', 'prompt': 'Q1', 'options': ['a', 'b'], 'correct_index': 0},
            {'id': 2, 'topic_id': 'integrals', 'type': 'short', 'prompt': 'Q2', 'model_answer': 'm'},
        ];

        test('falls back to saved questions for the topic', () async {
            final api = FakeApi(onPost: (path, data) => {'questions': questions});
            final repo = PracticeRepository(api, db, SyncService(api, db));
            await repo.quiz('c1');

            api.onPost = null;//Now offline
            final offlineQuiz = await repo.quiz('c1', topicId: 'integrals');

            expect([for (final question in offlineQuiz) question.id], ['2']);
        });

        test('reports the connection error when nothing is saved', () async {
            final api = FakeApi();
            final repo = PracticeRepository(api, db, SyncService(api, db));

            expect(repo.quiz('c1'), throwsA(isA<Exception>()));
        });

        test('keeps answers on the phone and queues them for the server', () async {
            final api = FakeApi();
            final repo = PracticeRepository(api, db, SyncService(api, db));

            await repo.recordAnswer(AnswerRecord(
                courseId: 'c1',
                questionId: '1',
                topicId: 'limits',
                score: 1,
                answeredAt: DateTime(2026, 11, 1),
            ));

            expect(repo.answers('c1').single.topicId, 'limits');
            expect(repo.answers('other'), isEmpty);
            final queued = db.readAll(Boxes.outbox).single as Map<String, dynamic>;
            expect(queued['path'], Endpoints.answers('c1'));
        });
    });
}
