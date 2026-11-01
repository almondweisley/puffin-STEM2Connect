//One message in the tutor chat. Tutor replies carry hints, the note pages they used,
//and whether the answer came from the student's notes or from general knowledge.

import '../../courses/models/course.dart';

class ChatMessage {
    const ChatMessage({
        required this.fromStudent,
        required this.text,
        this.hints = const [],
        this.grounded = true,
        this.sources = const [],
        this.answerShown = true,
    });

    final bool fromStudent;
    final String text;
    final List<String> hints;
    //False when the tutor answered from general knowledge instead of the notes
    final bool grounded;
    final List<NoteSource> sources;
    //In hint-first mode the full answer stays hidden until the student asks for it
    final bool answerShown;

    factory ChatMessage.student(String text) => ChatMessage(fromStudent: true, text: text);

    //Builds a tutor message from the tutor endpoint's reply
    factory ChatMessage.fromReply(Map<String, dynamic> json) {
        final hints = [for (final hint in json['hints'] as List? ?? const []) hint as String];
        return ChatMessage(
            fromStudent: false,
            text: json['answer'] as String? ?? '',
            hints: hints,
            grounded: json['grounded'] as bool? ?? false,
            sources: _sources(json['sources']),
            answerShown: hints.isEmpty,
        );
    }

    ChatMessage showAnswer() => ChatMessage(
        fromStudent: fromStudent,
        text: text,
        hints: hints,
        grounded: grounded,
        sources: sources,
    );

    factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        fromStudent: json['from_student'] as bool? ?? false,
        text: json['text'] as String? ?? '',
        hints: [for (final hint in json['hints'] as List? ?? const []) hint as String],
        grounded: json['grounded'] as bool? ?? true,
        sources: _sources(json['sources']),
        answerShown: json['answer_shown'] as bool? ?? true,
    );

    Map<String, dynamic> toJson() => {
        'from_student': fromStudent,
        'text': text,
        'hints': hints,
        'grounded': grounded,
        'sources': [for (final source in sources) source.toJson()],
        'answer_shown': answerShown,
    };

    static List<NoteSource> _sources(Object? json) => [
        for (final source in json as List? ?? const [])
            NoteSource.fromJson(source as Map<String, dynamic>),
    ];
}
