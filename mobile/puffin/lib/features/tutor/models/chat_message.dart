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
        this.question = '',
    });

    final bool fromStudent;
    final String text;
    final List<String> hints;
    //False when the tutor answered from general knowledge instead of the notes
    final bool grounded;
    final List<NoteSource> sources;
    //In hint-first mode the full answer stays hidden until the student asks for it
    final bool answerShown;
    //The question a tutor reply answers, so a hint can be followed by the full answer
    final String question;

    factory ChatMessage.student(String text) => ChatMessage(fromStudent: true, text: text);

    //Builds a tutor message from the ask endpoint's reply.
    //In hint mode the reply is only a hint. The answer is asked for separately when the student wants it.
    factory ChatMessage.fromReply(Map<String, dynamic> json, {String question = ''}) {
        final answer = (json['answer'] as String? ?? '').trim();
        final hint = json['mode'] == 'hint';
        return ChatMessage(
            fromStudent: false,
            text: hint ? '' : answer,
            hints: hint ? [answer] : const [],
            grounded: json['source'] == 'notes',
            sources: [
                for (final source in json['sources'] as List? ?? const [])
                    NoteSource(
                        fileName: (source as Map<String, dynamic>)['document'] as String? ?? '',
                        page: (source['page'] as num?)?.toInt() ?? 0,
                    ),
            ],
            answerShown: !hint,
            question: question,
        );
    }

    //For replies saved before hints were asked for separately: the answer is already here
    ChatMessage showAnswer() => ChatMessage(
        fromStudent: fromStudent,
        text: text,
        hints: hints,
        grounded: grounded,
        sources: sources,
        question: question,
    );

    //Keeps the hint and adds the full answer under it
    ChatMessage withAnswer(ChatMessage full) => ChatMessage(
        fromStudent: false,
        text: full.text,
        hints: hints,
        grounded: full.grounded,
        sources: full.sources,
        question: question,
    );

    factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        fromStudent: json['from_student'] as bool? ?? false,
        text: json['text'] as String? ?? '',
        hints: [for (final hint in json['hints'] as List? ?? const []) hint as String],
        grounded: json['grounded'] as bool? ?? true,
        sources: [
            for (final source in json['sources'] as List? ?? const [])
                NoteSource.fromJson(source as Map<String, dynamic>),
        ],
        answerShown: json['answer_shown'] as bool? ?? true,
        question: json['question'] as String? ?? '',
    );

    Map<String, dynamic> toJson() => {
        'from_student': fromStudent,
        'text': text,
        'hints': hints,
        'grounded': grounded,
        'sources': [for (final source in sources) source.toJson()],
        'answer_shown': answerShown,
        'question': question,
    };
}
