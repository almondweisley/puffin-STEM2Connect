//Sends questions to the tutor and keeps each course's chat on the phone

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/storage/local_db.dart';
import '../models/chat_message.dart';

class TutorRepository {
    TutorRepository(this._api, this._db);

    //How many earlier messages go with each question, so follow-ups make sense
    static const historySent = 6;

    final ApiClient _api;
    final LocalDb _db;

    List<ChatMessage> history(String courseId) => [
        for (final json in _db.read(Boxes.chats, courseId) as List? ?? const [])
            ChatMessage.fromJson(json as Map<String, dynamic>),
    ];

    Future<void> saveHistory(String courseId, List<ChatMessage> messages) =>
        _db.write(Boxes.chats, courseId, [for (final message in messages) message.toJson()]);

    Future<ChatMessage> ask(
        String courseId,
        String question, {
        required bool hintFirst,
        List<ChatMessage> history = const [],
    }) async {
        final recent = history.length > historySent ? history.sublist(history.length - historySent) : history;
        final data = await _api.post(Endpoints.tutor(courseId), data: {
            'question': question,
            'hint_first': hintFirst,
            'history': [
                for (final message in recent) {'role': message.fromStudent ? 'student' : 'tutor', 'text': message.text},
            ],
        });
        return ChatMessage.fromReply(data as Map<String, dynamic>);
    }

    //Hint-first is on until the student turns it off
    bool get hintFirst => _db.read(Boxes.settings, 'hint_first') as bool? ?? true;

    Future<void> setHintFirst(bool value) => _db.write(Boxes.settings, 'hint_first', value);
}

final tutorRepositoryProvider = Provider<TutorRepository>(
    (ref) => TutorRepository(ref.watch(apiClientProvider), ref.watch(localDbProvider)),
);
