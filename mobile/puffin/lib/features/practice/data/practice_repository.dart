//Practice questions, marking and flashcards. Questions are kept on the phone so practice still works offline,
//and each marked question becomes a flashcard with its marking guide on the back.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/storage/local_db.dart';
import '../models/flashcard.dart';
import '../models/question.dart';

class PracticeRepository {
    PracticeRepository(this._api, this._db);

    //Saved questions per course, so the phone's storage doesn't keep growing
    static const maxSavedQuestions = 200;

    final ApiClient _api;
    final LocalDb _db;

    //New questions on one topic from the server. Offline, saved questions the student hasn't answered yet.
    Future<List<Question>> quiz(String courseId, {required String topicId, int count = 5}) async {
        try {
            final data = await _api.post(
                Endpoints.practiceQuestions(courseId),
                data: {'topic': int.tryParse(topicId) ?? topicId, 'count': count},
            );
            final questions = [
                for (final json in (data as Map<String, dynamic>)['questions'] as List)
                    Question.fromJson(json as Map<String, dynamic>),
            ];
            await _saveQuestions(courseId, questions);
            return questions;
        } catch (error) {
            if (!isOffline(error)) rethrow;
            final answered = {for (final answer in answers(courseId)) answer.questionId};
            final saved = savedQuestions(courseId)
                .where((question) => question.topicId == topicId && !answered.contains(question.id))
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

    //The AI on the server marks the answer and records it, so weak topics also count on the server.
    //The marking guide is kept with the question for flashcards.
    Future<MarkResult> mark(String courseId, Question question, String answer) async {
        final data = await _api.post(Endpoints.answerQuestion(question.id), data: {'answer': answer});
        final result = MarkResult.fromJson(data as Map<String, dynamic>);
        if (result.markingGuide.isNotEmpty) {
            await _saveQuestions(courseId, [question.withModelAnswer(result.markingGuide)]);
        }
        return result;
    }

    List<AnswerRecord> answers(String courseId) => [
        for (final json in _db.readAll(Boxes.answers))
            if ((json as Map<String, dynamic>)['course_id'] == courseId) AnswerRecord.fromJson(json),
    ];

    //Kept on the phone for the weak-topic scores. The server already has the answers it marked.
    Future<void> recordAnswer(AnswerRecord record) => _db.add(Boxes.answers, record.toJson());

    //Questions the student has answered, with the marking guide on the back
    Future<List<Flashcard>> flashcards(String courseId) async => [
        for (final question in savedQuestions(courseId))
            if (question.modelAnswer.isNotEmpty)
                Flashcard(id: question.id, topicId: question.topicId, front: question.prompt, back: question.modelAnswer),
    ];
}

final practiceRepositoryProvider = Provider<PracticeRepository>(
    (ref) => PracticeRepository(ref.watch(apiClientProvider), ref.watch(localDbProvider)),
);
