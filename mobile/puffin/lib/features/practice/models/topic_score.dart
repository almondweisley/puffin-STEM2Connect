//How well the student is doing on each topic, worked out on the phone from their recent answers

import '../../courses/models/course.dart';
import 'question.dart';

class TopicScore {
    const TopicScore({required this.topic, required this.answered, required this.average});

    //A topic needs this many answers before it can be called weak
    static const minAnswers = 2;
    //Average score below which a topic counts as weak
    static const weakBelow = 0.6;
    //Only the latest answers count, so a topic stops being weak once the student improves
    static const recentAnswers = 10;

    final Topic topic;
    final int answered;
    //Average of the recent answers, from 0 to 1
    final double average;

    bool get isWeak => answered >= minAnswers && average < weakBelow;
}

//Scores every topic in syllabus order
List<TopicScore> scoreTopics(List<Topic> topics, List<AnswerRecord> answers) {
    final byTopic = <String, List<AnswerRecord>>{};
    for (final answer in answers) {
        byTopic.putIfAbsent(answer.topicId, () => []).add(answer);
    }
    return [for (final topic in topics) _score(topic, byTopic[topic.id] ?? const [])];
}

//Weak topics only, weakest first
List<TopicScore> weakTopics(List<TopicScore> scores) =>
    scores.where((score) => score.isWeak).toList()..sort((a, b) => a.average.compareTo(b.average));

TopicScore _score(Topic topic, List<AnswerRecord> answers) {
    final recent = ([...answers]..sort((a, b) => b.answeredAt.compareTo(a.answeredAt)))
        .take(TopicScore.recentAnswers)
        .toList();
    final average = recent.isEmpty
        ? 0.0
        : recent.map((answer) => answer.score).reduce((a, b) => a + b) / recent.length;
    return TopicScore(topic: topic, answered: answers.length, average: average);
}
