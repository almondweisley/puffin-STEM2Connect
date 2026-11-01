//Practice questions, the mark for an answer, and the record kept on the phone to find weak topics

import '../../courses/models/course.dart';

enum QuestionType { multipleChoice, shortAnswer }

class Question {
    const Question({
        required this.id,
        required this.topicId,
        required this.type,
        required this.prompt,
        this.options = const [],
        this.correctIndex,
        this.modelAnswer = '',
        this.explanation = '',
        this.source,
    });

    final String id;
    final String topicId;
    final QuestionType type;
    final String prompt;
    //Multiple choice only. The answer key comes with the question so these can be marked offline.
    final List<String> options;
    final int? correctIndex;
    //Short answer only. Shown when the answer can't be marked by the server.
    final String modelAnswer;
    final String explanation;
    final NoteSource? source;

    factory Question.fromJson(Map<String, dynamic> json) => Question(
        id: '${json['id']}',
        topicId: '${json['topic_id']}',
        type: json['type'] == 'mcq' ? QuestionType.multipleChoice : QuestionType.shortAnswer,
        prompt: json['prompt'] as String? ?? '',
        options: [for (final option in json['options'] as List? ?? const []) option as String],
        correctIndex: (json['correct_index'] as num?)?.toInt(),
        modelAnswer: json['model_answer'] as String? ?? '',
        explanation: json['explanation'] as String? ?? '',
        source: json['source'] == null ? null : NoteSource.fromJson(json['source'] as Map<String, dynamic>),
    );

    Map<String, dynamic> toJson() => {
        'id': id,
        'topic_id': topicId,
        'type': type == QuestionType.multipleChoice ? 'mcq' : 'short',
        'prompt': prompt,
        'options': options,
        'correct_index': correctIndex,
        'model_answer': modelAnswer,
        'explanation': explanation,
        'source': source?.toJson(),
    };
}

class MarkResult {
    const MarkResult({required this.score, required this.feedback});

    //From 0 to 1
    final double score;
    final String feedback;

    bool get isCorrect => score >= 0.5;

    factory MarkResult.fromJson(Map<String, dynamic> json) => MarkResult(
        score: (json['score'] as num?)?.toDouble() ?? 0,
        feedback: json['feedback'] as String? ?? '',
    );
}

class AnswerRecord {
    const AnswerRecord({
        required this.courseId,
        required this.questionId,
        required this.topicId,
        required this.score,
        required this.answeredAt,
    });

    final String courseId;
    final String questionId;
    final String topicId;
    final double score;
    final DateTime answeredAt;

    factory AnswerRecord.fromJson(Map<String, dynamic> json) => AnswerRecord(
        courseId: '${json['course_id']}',
        questionId: '${json['question_id']}',
        topicId: '${json['topic_id']}',
        score: (json['score'] as num).toDouble(),
        answeredAt: DateTime.parse(json['answered_at'] as String),
    );

    Map<String, dynamic> toJson() => {
        'course_id': courseId,
        'question_id': questionId,
        'topic_id': topicId,
        'score': score,
        'answered_at': answeredAt.toUtc().toIso8601String(),
    };
}
