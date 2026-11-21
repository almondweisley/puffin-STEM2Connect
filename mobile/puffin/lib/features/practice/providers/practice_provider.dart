//Answers given so far, the topic scores and weak topics worked out from them, and flashcards

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../courses/providers/courses_provider.dart';
import '../data/practice_repository.dart';
import '../models/flashcard.dart';
import '../models/question.dart';
import '../models/topic_score.dart';

class Answers extends Notifier<List<AnswerRecord>> {
    Answers(this.courseId);

    final String courseId;

    @override
    List<AnswerRecord> build() => ref.read(practiceRepositoryProvider).answers(courseId);

    Future<void> record(AnswerRecord answer) async {
        state = [...state, answer];
        await ref.read(practiceRepositoryProvider).recordAnswer(answer);
    }
}

final answersProvider = NotifierProvider.family<Answers, List<AnswerRecord>, String>(Answers.new);

//Every topic in syllabus order with its score
final topicScoresProvider = Provider.family<List<TopicScore>, String>((ref, courseId) {
    final topics = ref.watch(courseProvider(courseId))?.topics ?? const [];
    return scoreTopics(topics, ref.watch(answersProvider(courseId)));
});

//Weakest first
final weakTopicsProvider = Provider.family<List<TopicScore>, String>(
    (ref, courseId) => weakTopics(ref.watch(topicScoresProvider(courseId))),
);

final flashcardsProvider = FutureProvider.family<List<Flashcard>, String>((ref, courseId) {
    //Built again after each answer, because a marked question adds a card
    ref.watch(answersProvider(courseId));
    return ref.read(practiceRepositoryProvider).flashcards(courseId);
});
