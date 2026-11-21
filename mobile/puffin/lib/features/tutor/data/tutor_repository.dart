//Sends questions to the tutor and keeps each course's chat on the phone

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/storage/local_db.dart';
import '../models/chat_message.dart';

class TutorRepository {
    TutorRepository(this._api, this._db);

    final ApiClient _api;
    final LocalDb _db;

    List<ChatMessage> history(String courseId) => [
        for (final json in _db.read(Boxes.chats, courseId) as List? ?? const [])
            ChatMessage.fromJson(json as Map<String, dynamic>),
    ];

    Future<void> saveHistory(String courseId, List<ChatMessage> messages) =>
        _db.write(Boxes.chats, courseId, [for (final message in messages) message.toJson()]);

    //Each question stands alone: the server answers from the notes, not from earlier messages.
    //With [hint] the reply is a hint to work it out, not the answer.
    Future<ChatMessage> ask(String courseId, String question, {required bool hint}) async {
        final data = await _api.post(Endpoints.tutor(courseId), data: {
            'question': question,
            'mode': hint ? 'hint' : 'full',
        });
        return ChatMessage.fromReply(data as Map<String, dynamic>, question: question);
    }

    //Hint-first is on until the student turns it off
    bool get hintFirst => _db.read(Boxes.settings, 'hint_first') as bool? ?? true;

    Future<void> setHintFirst(bool value) => _db.write(Boxes.settings, 'hint_first', value);
}

final tutorRepositoryProvider = Provider<TutorRepository>(
    (ref) => TutorRepository(ref.watch(apiClientProvider), ref.watch(localDbProvider)),
);
