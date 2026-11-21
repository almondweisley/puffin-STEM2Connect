//The tutor chat for each course, and the hint-first setting

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tutor_repository.dart';
import '../models/chat_message.dart';

class TutorState {
    const TutorState({this.messages = const [], this.waiting = false});

    final List<ChatMessage> messages;
    //True while the tutor is working on an answer
    final bool waiting;
}

class TutorChat extends Notifier<TutorState> {
    TutorChat(this.courseId);

    final String courseId;

    TutorRepository get _repo => ref.read(tutorRepositoryProvider);

    @override
    TutorState build() => TutorState(messages: _repo.history(courseId));

    //If the question can't be sent it is taken back out of the chat and the error is rethrown
    Future<void> ask(String question) async {
        final before = state.messages;
        state = TutorState(messages: [...before, ChatMessage.student(question)], waiting: true);
        try {
            final reply = await _repo.ask(courseId, question, hint: ref.read(hintFirstProvider));
            _save([...state.messages, reply]);
        } catch (_) {
            state = TutorState(messages: before);
            rethrow;
        }
    }

    //After a hint, asks the same question again for the full answer. Errors are rethrown.
    Future<void> showAnswer(int index) async {
        if (index >= state.messages.length) return;
        final message = state.messages[index];
        //Replies saved by older versions already hold the answer
        if (message.text.isNotEmpty || message.question.isEmpty) {
            _replace(index, message.showAnswer());
            return;
        }
        state = TutorState(messages: state.messages, waiting: true);
        try {
            final full = await _repo.ask(courseId, message.question, hint: false);
            _replace(index, message.withAnswer(full));
        } catch (_) {
            state = TutorState(messages: state.messages);
            rethrow;
        }
    }

    void _replace(int index, ChatMessage message) {
        final messages = [...state.messages];
        if (index < messages.length) messages[index] = message;
        _save(messages);
    }

    void clear() => _save(const []);

    void _save(List<ChatMessage> messages) {
        state = TutorState(messages: messages);
        unawaited(_repo.saveHistory(courseId, messages));
    }
}

final tutorChatProvider = NotifierProvider.family<TutorChat, TutorState, String>(TutorChat.new);

//Hint-first gives hints and guiding questions before the full answer, so students work it out themselves
class HintFirst extends Notifier<bool> {
    @override
    bool build() => ref.read(tutorRepositoryProvider).hintFirst;

    void set(bool value) {
        state = value;
        unawaited(ref.read(tutorRepositoryProvider).setHintFirst(value));
    }
}

final hintFirstProvider = NotifierProvider<HintFirst, bool>(HintFirst.new);
