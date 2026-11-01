//Quizzes, marking and flashcards. Questions and cards are kept on the phone so practice still works offline.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/storage/local_db.dart';
import '../../../core/storage/sync_service.dart';
import '../models/flashcard.dart';
import '../models/question.dart';

class PracticeRepository {
    PracticeRepository(this._api, this._db, this._sync);

    //Saved questions per course, so the phone's storage doesn't keep growing
    static const maxSavedQuestions = 200;

    final ApiClient _api;
    final LocalDb _db;
    final SyncService _sync;

    //New questions from the server, or saved ones when there's no connection
    Future<List<Question>> quiz(String courseId, {String? topicId, int count = 5}) async {
        try {
            final data = await _api.post(Endpoints.quiz(courseId), data: {'topic_id': topicId, 'count': count});
            final questions = [
                for (final json in (data as Map<String, dynamic>)['questions'] as List)
                    Question.fromJson(json as Map<String, dynamic>),
            ];
            await _saveQuestions(courseId, questions);
            return questions;
        } catch (error) {
            if (!isOffline(error)) rethrow;
            final saved = savedQuestions(courseId)
                .where((question) => topicId == null || question.topicId == topicId)
                .toList()
              ..shuffle();
            if (saved.isEmpty) rethrow;
            return saved.take(count).toList();
        }
    }

    List<Question> savedQuestions(String courseId) => [
        for (final json in _db.read(Boxes.questions, courseId) as List? ?? const [])
            Question.fromJson(json as Map<String, dynamic>),
    ];

    Future<void> _saveQuestions(String courseId, List<Question> fresh) async {
        final byId = {
            for (final question in savedQuestions(courseId)) question.id: question,
            for (final question in fresh) question.id: question,
        };
        final kept = byId.values.toList();
        final newest = kept.length > maxSavedQuestions ? kept.sublist(kept.length - maxSavedQuestions) : kept;
        await _db.write(Boxes.questions, courseId, [for (final question in newest) question.toJson()]);
    }

    //Short answers are marked by the AI on the server
    Future<MarkResult> mark(Question question, String answer) async {
        final data = await _api.post(Endpoints.markAnswer(question.id), data: {'answer': answer});
        return MarkResult.fromJson(data as Map<String, dynamic>);
    }

    List<AnswerRecord> answers(String courseId) => [
        for (final json in _db.readAll(Boxes.answers))
            if ((json as Map<String, dynamic>)['course_id'] == courseId) AnswerRecord.fromJson(json),
    ];

    //Saved on the phone straight away, and sent to the server whenever there's a connection
    Future<void> recordAnswer(AnswerRecord record) async {
        await _db.add(Boxes.answers, record.toJson());
        await _sync.enqueue(Endpoints.answers(record.courseId), record.toJson());
    }

    Future<List<Flashcard>> flashcards(String courseId) async {
        try {
            final data = await _api.get(Endpoints.flashcards(courseId)) as List;
            final cards = [for (final json in data) Flashcard.fromJson(json as Map<String, dynamic>)];
            await _db.write(Boxes.flashcards, courseId, [for (final card in cards) card.toJson()]);
            return cards;
        } catch (error) {
            final saved = savedFlashcards(courseId);
            if (!isOffline(error) || saved.isEmpty) rethrow;
            return saved;
        }
    }

    List<Flashcard> savedFlashcards(String courseId) => [
        for (final json in _db.read(Boxes.flashcards, courseId) as List? ?? const [])
            Flashcard.fromJson(json as Map<String, dynamic>),
    ];
}

final practiceRepositoryProvider = Provider<PracticeRepository>(
    (ref) => PracticeRepository(
        ref.watch(apiClientProvider),
        ref.watch(localDbProvider),
        ref.watch(syncServiceProvider),
    ),
);
