//One chat bubble. Tutor replies say when they aren't from the notes, show hints before the
//answer in hint-first mode, and link to the note pages they used.

import 'package:flutter/material.dart';

import '../../courses/models/course.dart';
import '../models/chat_message.dart';

class MessageBubble extends StatelessWidget {
    const MessageBubble({super.key, required this.message, this.onShowAnswer});

    final ChatMessage message;
    final VoidCallback? onShowAnswer;

    @override
    Widget build(BuildContext context) {
        final colors = Theme.of(context).colorScheme;
        final fromStudent = message.fromStudent;
        return Align(
            alignment: fromStudent ? Alignment.centerRight : Alignment.centerLeft,
            child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.85),
                child: Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: fromStudent ? colors.primaryContainer : colors.surfaceContainerHighest,
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: fromStudent
                            ? SelectableText(message.text)
                            : _TutorReply(message: message, onShowAnswer: onShowAnswer),
                    ),
                ),
            ),
        );
    }
}

class _TutorReply extends StatelessWidget {
    const _TutorReply({required this.message, this.onShowAnswer});

    final ChatMessage message;
    final VoidCallback? onShowAnswer;

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                if (!message.grounded) ...[
                    const _NotInNotesWarning(),
                    const SizedBox(height: 8),
                ],
                if (message.hints.isNotEmpty) ...[
                    Text(message.hints.length == 1 ? 'Hint' : 'Hints', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    if (message.hints.length == 1)
                        Text(message.hints.single)
                    else
                        for (final hint in message.hints)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text('•  $hint'),
                            ),
                ],
                if (message.answerShown) ...[
                    if (message.hints.isNotEmpty) ...[
                        const Divider(height: 20),
                        Text('Answer', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 4),
                    ],
                    SelectableText(message.text),
                ] else ...[
                    const SizedBox(height: 8),
                    FilledButton.tonal(onPressed: onShowAnswer, child: const Text('Show full answer')),
                ],
                if (message.sources.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                            for (final source in message.sources)
                                ActionChip(
                                    avatar: const Icon(Icons.description_outlined, size: 18),
                                    label: Text(source.label),
                                    onPressed: () => _showSource(context, source),
                                ),
                        ],
                    ),
                ],
            ],
        );
    }

    void _showSource(BuildContext context, NoteSource source) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Text(source.label, style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 12),
                        Text(source.snippet.isEmpty ? 'From page ${source.page} of your notes.' : '“${source.snippet}”'),
                    ],
                ),
            ),
        ),
    );
}

class _NotInNotesWarning extends StatelessWidget {
    const _NotInNotesWarning();

    @override
    Widget build(BuildContext context) {
        final colors = Theme.of(context).colorScheme;
        return Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: colors.tertiaryContainer, borderRadius: BorderRadius.circular(8)),
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                    Icon(Icons.info_outline, size: 18, color: colors.onTertiaryContainer),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(
                            'Not in your notes. This answer is from general knowledge, '
                            'so check it against your lecture notes or textbook.',
                            style: TextStyle(color: colors.onTertiaryContainer),
                        ),
                    ),
                ],
            ),
        );
    }
}
