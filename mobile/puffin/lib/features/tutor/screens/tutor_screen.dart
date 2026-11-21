import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/widgets/empty_state.dart';
import '../../courses/models/course.dart';
import '../../courses/widgets/course_scaffold.dart';
import '../providers/tutor_provider.dart';
import '../widgets/message_bubble.dart';

class TutorScreen extends ConsumerWidget {
    const TutorScreen({super.key});

    @override
    Widget build (BuildContext context, WidgetRef ref) {
        return CourseScaffold(
            title: 'Tutor',
            actions: (course) => [
                const _HintFirstToggle(),
                IconButton(
                    tooltip: 'Clear chat',
                    icon: const Icon(Icons.delete_sweep_outlined),
                    onPressed: () => _confirmClear(context, ref, course),
                ),
            ],
            body: (context, course) => _ChatBody(key: ValueKey(course.id), course: course),
        );
    }

    Future<void> _confirmClear(BuildContext context, WidgetRef ref, Course course) async {
        final clear = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
                title: const Text('Clear this chat?'),
                content: Text('Your questions and answers for ${course.displayName} will be deleted.'),
                actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
                ],
            ),
        );
        if (clear ?? false) ref.read(tutorChatProvider(course.id).notifier).clear();
    }
}

class _HintFirstToggle extends ConsumerWidget {
    const _HintFirstToggle();

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        final hintFirst = ref.watch(hintFirstProvider);
        return IconButton(
            isSelected: hintFirst,
            tooltip: hintFirst ? 'Hint-first is on' : 'Hint-first is off',
            icon: const Icon(Icons.lightbulb_outline),
            selectedIcon: const Icon(Icons.lightbulb),
            onPressed: () {
                ref.read(hintFirstProvider.notifier).set(!hintFirst);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                      content: Text(!hintFirst
                          ? "Hint-first on: you'll get hints to work it out before the full answer."
                          : 'Hint-first off: the tutor will answer straight away.'),
                  ));
            },
        );
    }
}

class _ChatBody extends ConsumerStatefulWidget {
    const _ChatBody({super.key, required this.course});

    final Course course;

    @override
    ConsumerState<_ChatBody> createState() => _ChatBodyState();
}

class _ChatBodyState extends ConsumerState<_ChatBody> {
    final _input = TextEditingController();

    @override
    void dispose() {
        _input.dispose();
        super.dispose();
    }

    Future<void> _send([String? suggestion]) async {
        final question = (suggestion ?? _input.text).trim();
        if (question.isEmpty) return;
        _input.clear();
        try {
            await ref.read(tutorChatProvider(widget.course.id).notifier).ask(question);
        } catch (error) {
            if (!mounted) return;
            //Put the question back so the student can send it again
            _input.text = question;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(error))));
        }
    }

    Future<void> _showAnswer(int position) async {
        try {
            await ref.read(tutorChatProvider(widget.course.id).notifier).showAnswer(position);
        } catch (error) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(error))));
        }
    }

    @override
    Widget build(BuildContext context) {
        final course = widget.course;
        final chat = ref.watch(tutorChatProvider(course.id));
        final messages = chat.messages;
        final extra = chat.waiting ? 1 : 0;
        return Column(
            children: [
                Expanded(
                    child: messages.isEmpty
                        ? _EmptyChat(course: course, onAsk: _send)
                        : ListView.builder(
                            reverse: true,//Newest at the bottom, next to the input
                            padding: const EdgeInsets.all(12),
                            itemCount: messages.length + extra,
                            itemBuilder: (context, index) {
                                if (index < extra) return const _Thinking();
                                final position = messages.length - 1 - (index - extra);
                                return MessageBubble(
                                    message: messages[position],
                                    //Off while the tutor is busy, so only one request runs at a time
                                    onShowAnswer: chat.waiting ? null : () => _showAnswer(position),
                                );
                            },
                        ),
                ),
                SafeArea(
                    top: false,
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
                        child: Row(
                            children: [
                                Expanded(
                                    child: TextField(
                                        controller: _input,
                                        minLines: 1,
                                        maxLines: 4,
                                        textInputAction: TextInputAction.send,
                                        onSubmitted: chat.waiting ? null : (_) => _send(),
                                        decoration: const InputDecoration(
                                            hintText: 'Ask a question about your notes',
                                            border: OutlineInputBorder(),
                                        ),
                                    ),
                                ),
                                const SizedBox(width: 8),
                                IconButton.filled(
                                    tooltip: 'Send',
                                    icon: const Icon(Icons.send),
                                    onPressed: chat.waiting ? null : () => _send(),
                                ),
                            ],
                        ),
                    ),
                ),
            ],
        );
    }
}

class _EmptyChat extends StatelessWidget {
    const _EmptyChat({required this.course, required this.onAsk});

    final Course course;
    final void Function(String question) onAsk;

    @override
    Widget build(BuildContext context) {
        return EmptyState(
            icon: Icons.school_outlined,
            title: 'Ask about ${course.code.isEmpty ? course.title : course.code}',
            message: 'Answers come from your own notes and show the page they came from. '
                'With hint-first on, you get hints to work it out before the full answer.',
            actions: [
                for (final topic in course.topics.take(3))
                    ActionChip(label: Text('Explain ${topic.title}'), onPressed: () => onAsk('Explain ${topic.title}')),
            ],
        );
    }
}

class _Thinking extends StatelessWidget {
    const _Thinking();

    @override
    Widget build(BuildContext context) {
        return Align(
            alignment: Alignment.centerLeft,
            child: Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                            SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                            SizedBox(width: 12),
                            Text('Reading your notes…'),
                        ],
                    ),
                ),
            ),
        );
    }
}
