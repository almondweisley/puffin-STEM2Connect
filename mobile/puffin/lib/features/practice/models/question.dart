//Practice questions, the mark for an answer, and the record kept on the phone to find weak topics

import '../../courses/models/course.dart';

enum QuestionType { multipleChoice, shortAnswer }

class Question {
    const Question({
        required this.id,
        required this.topicId,
        required this.type,
        required this.prompt,
        this.maxMarks = 1,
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
    final int maxMarks;
    //Multiple choice only. The answer key comes with the question so these can be marked offline.
    final List<String> options;
    final int? correctIndex;
    //Short answer only. The server's marking guide, saved once the question has been marked.
    final String modelAnswer;
    final String explanation;
    final NoteSource? source;

    //Reads the server's format ({id, topic, text, max_marks}) and the one saved on the phone
    factory Question.fromJson(Map<String, dynamic> json) => Question(
        id: '${json['id']}',
        topicId: '${json['topic_id'] ?? json['topic']}',
        type: json['type'] == 'mcq' ? QuestionType.multipleChoice : QuestionType.shortAnswer,
        prompt: json['prompt'] as String? ?? json['text'] as String? ?? '',
        maxMarks: (json['max_marks'] as num?)?.toInt() ?? 1,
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
        'max_marks': maxMarks,
        'options': options,
        'correct_index': correctIndex,
        'model_answer': modelAnswer,
        'explanation': explanation,
        'source': source?.toJson(),
    };

    Question withModelAnswer(String modelAnswer) => Question(
        id: id,
        topicId: topicId,
        type: type,
        prompt: prompt,
        maxMarks: maxMarks,
        options: options,
        correctIndex: correctIndex,
        modelAnswer: modelAnswer,
        explanation: explanation,
        source: source,
    );
}

class MarkResult {
    const MarkResult({required this.score, required this.feedback, this.marks, this.maxMarks, this.markingGuide = ''});

    //From 0 to 1
    final double score;
    final String feedback;
    //Set when the server marked the answer
    final int? marks;
    final int? maxMarks;
    //What a full answer needed, shown once the answer is marked
    final String markingGuide;

    bool get isCorrect => score >= 0.5;

    //Reads the marked attempt from the answer endpoint
    factory MarkResult.fromJson(Map<String, dynamic> json) {
        final marks = (json['marks_awarded'] as num?)?.toInt() ?? 0;
        final maxMarks = (json['max_marks'] as num?)?.toInt() ?? 0;
        return MarkResult(
            score: maxMarks > 0 ? marks / maxMarks : 0,
            feedback: json['feedback'] as String? ?? '',
            marks: marks,
            maxMarks: maxMarks,
            markingGuide: json['marking_guide'] as String? ?? '',
        );
    }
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
