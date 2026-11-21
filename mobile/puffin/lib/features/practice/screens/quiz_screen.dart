//A short quiz on one topic. Written answers are marked by the AI on the server, which sends the
//marks and the marking guide. Offline, the student marks saved questions themselves.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../../../core/widgets/empty_state.dart';
import '../../courses/providers/courses_provider.dart';
import '../data/practice_repository.dart';
import '../models/question.dart';
import '../providers/practice_provider.dart';

class QuizScreen extends ConsumerStatefulWidget {
    const QuizScreen({super.key, required this.courseId, required this.topicId});

    final String courseId;
    final String topicId;

    @override
    ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
    late Future<List<Question>> _questions;
    final _answer = TextEditingController();
    final _records = <AnswerRecord>[];
    int _index = 0;
    int? _choice;
    MarkResult? _result;
    bool _marking = false;
    //Offline: the student compares their answer with the model answer
    bool _selfMarking = false;

    @override
    void initState() {
        super.initState();
        _questions = _load();
    }

    @override
    void dispose() {
        _answer.dispose();
        super.dispose();
    }

    Future<List<Question>> _load() =>
        ref.read(practiceRepositoryProvider).quiz(widget.courseId, topicId: widget.topicId);

    void _restart() => setState(() {
        _questions = _load();
        _records.clear();
        _index = 0;
        _resetAnswer();
    });

    void _resetAnswer() {
        _choice = null;
        _answer.clear();
        _result = null;
        _selfMarking = false;
    }

    Future<void> _check(Question question) async {
        if (question.type == QuestionType.multipleChoice) {
            final correct = _choice == question.correctIndex;
            _finish(question, MarkResult(score: correct ? 1 : 0, feedback: question.explanation));
            return;
        }
        setState(() => _marking = true);
        try {
            final result = await ref.read(practiceRepositoryProvider).mark(widget.courseId, question, _answer.text.trim());
            if (mounted) _finish(question, result);
        } catch (error) {
            if (!mounted) return;
            if (isOffline(error)) {
                setState(() => _selfMarking = true);
            } else {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(error))));
            }
        } finally {
            if (mounted) setState(() => _marking = false);
        }
    }

    void _finish(Question question, MarkResult result) {
        final record = AnswerRecord(
            courseId: widget.courseId,
            questionId: question.id,
            topicId: question.topicId,
            score: result.score,
            answeredAt: DateTime.now(),
        );
        _records.add(record);
        unawaited(ref.read(answersProvider(widget.courseId).notifier).record(record));
        setState(() {
            _result = result;
            _selfMarking = false;
        });
    }

    void _next() => setState(() {
        _index++;
        _resetAnswer();
    });

    @override
    Widget build(BuildContext context) {
        final course = ref.watch(courseProvider(widget.courseId));
        final topic = course?.topic(widget.topicId);
        return Scaffold(
            appBar: AppBar(title: Text(topic == null ? 'Quiz' : 'Quiz · ${topic.title}')),
            body: FutureBuilder<List<Question>>(
                future: _questions,
                builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                    CircularProgressIndicator(),
                                    SizedBox(height: 16),
                                    Text('Writing questions from your notes…'),
                                ],
                            ),
                        );
                    }
                    if (snapshot.hasError) {
                        return EmptyState(
                            icon: Icons.cloud_off_outlined,
                            title: "Couldn't load questions",
                            message: describeError(snapshot.error!),
                            actions: [FilledButton(onPressed: _restart, child: const Text('Try again'))],
                        );
                    }
                    final questions = snapshot.data!;
                    if (questions.isEmpty) {
                        return const EmptyState(
                            icon: Icons.quiz_outlined,
                            title: 'No questions yet',
                            message: 'Upload a past paper or more notes for this unit so Puffin can write questions.',
                        );
                    }
                    if (_index >= questions.length) {
                        return _Results(records: _records, onAgain: _restart, onDone: () => context.pop());
                    }
                    return _questionView(context, questions);
                },
            ),
        );
    }

    Widget _questionView(BuildContext context, List<Question> questions) {
        final theme = Theme.of(context);
        final question = questions[_index];
        final isChoice = question.type == QuestionType.multipleChoice;
        final answered = _result != null;
        final canCheck = isChoice ? _choice != null : _answer.text.trim().isNotEmpty;
        return ListView(
            padding: const EdgeInsets.all(16),
            children: [
                LinearProgressIndicator(value: _index / questions.length),
                const SizedBox(height: 12),
                Text('Question ${_index + 1} of ${questions.length}', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Text(question.prompt, style: theme.textTheme.titleMedium),
                if (!isChoice) ...[
                    const SizedBox(height: 4),
                    Text('${question.maxMarks} ${question.maxMarks == 1 ? 'mark' : 'marks'}', style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: 16),
                if (isChoice)
                    for (final (index, option) in question.options.indexed)
                        _OptionTile(
                            letter: String.fromCharCode(65 + index),
                            text: option,
                            selected: _choice == index,
                            //After marking, show the right answer and whether the pick was wrong
                            correct: answered && index == question.correctIndex,
                            wrong: answered && index == _choice && index != question.correctIndex,
                            onTap: answered ? null : () => setState(() => _choice = index),
                        )
                else
                    TextField(
                        controller: _answer,
                        enabled: !answered && !_selfMarking,
                        minLines: 3,
                        maxLines: 6,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'Your answer', border: OutlineInputBorder()),
                    ),
                if (_selfMarking) ...[
                    const SizedBox(height: 16),
                    _SelfMark(
                        modelAnswer: question.modelAnswer,
                        onMarked: (gotIt) => _finish(
                            question,
                            MarkResult(score: gotIt ? 1 : 0, feedback: 'Marked by you while offline.'),
                        ),
                    ),
                ],
                if (_result != null) ...[
                    const SizedBox(height: 16),
                    _Feedback(question: question, result: _result!),
                ],
                const SizedBox(height: 24),
                if (answered)
                    FilledButton(
                        onPressed: _next,
                        child: Text(_index == questions.length - 1 ? 'See results' : 'Next question'),
                    )
                else if (!_selfMarking)
                    FilledButton(
                        onPressed: canCheck && !_marking ? () => _check(question) : null,
                        child: _marking
                            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Check answer'),
                    ),
            ],
        );
    }
}

class _OptionTile extends StatelessWidget {
    const _OptionTile({
        required this.letter,
        required this.text,
        required this.selected,
        required this.correct,
        required this.wrong,
        this.onTap,
    });

    final String letter;
    final String text;
    final bool selected;
    final bool correct;
    final bool wrong;
    final VoidCallback? onTap;

    @override
    Widget build(BuildContext context) {
        final colors = Theme.of(context).colorScheme;
        final background = correct
            ? colors.primaryContainer
            : wrong
                ? colors.errorContainer
                : null;
        return Card(
            color: background,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: selected ? colors.primary : colors.outlineVariant, width: selected ? 2 : 1),
            ),
            child: ListTile(
                leading: CircleAvatar(radius: 14, child: Text(letter)),
                title: Text(text),
                trailing: correct
                    ? Icon(Icons.check_circle, color: colors.primary)
                    : wrong
                        ? Icon(Icons.cancel, color: colors.error)
                        : null,
                onTap: onTap,
            ),
        );
    }
}

class _Feedback extends StatelessWidget {
    const _Feedback({required this.question, required this.result});

    final Question question;
    final MarkResult result;

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final correct = result.isCorrect;
        final verdict = result.score >= 1
            ? (result.marks == null ? 'Correct' : 'Full marks')
            : correct
                ? 'Partly right'
                : 'Not quite';
        final heading = result.marks == null ? verdict : '$verdict · ${result.marks} of ${result.maxMarks} marks';
        //The server's guide once marked; offline, the guide saved with the question, if any
        final guide = result.markingGuide.isNotEmpty ? result.markingGuide : question.modelAnswer;
        final foreground = correct ? colors.onPrimaryContainer : colors.onErrorContainer;
        return Card(
            color: correct ? colors.primaryContainer : colors.errorContainer,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: DefaultTextStyle.merge(
                    style: TextStyle(color: foreground),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Row(
                                children: [
                                    Icon(correct ? Icons.check_circle : Icons.cancel, color: foreground),
                                    const SizedBox(width: 8),
                                    Text(heading, style: theme.textTheme.titleMedium?.copyWith(color: foreground)),
                                ],
                            ),
                            if (result.feedback.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(result.feedback),
                            ],
                            if (result.score < 1 && question.type == QuestionType.shortAnswer && guide.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text('Marking guide: $guide'),
                            ],
                            if (question.source != null) ...[
                                const SizedBox(height: 8),
                                Text('Revise: ${question.source!.label}', style: const TextStyle(fontStyle: FontStyle.italic)),
                            ],
                        ],
                    ),
                ),
            ),
        );
    }
}

class _SelfMark extends StatelessWidget {
    const _SelfMark({required this.modelAnswer, required this.onMarked});

    final String modelAnswer;
    final void Function(bool gotIt) onMarked;

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        return Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Text(modelAnswer.isEmpty
                            ? "You're offline, so check your answer against your notes and mark it yourself."
                            : "You're offline, so compare your answer with the marking guide and mark it yourself."),
                        if (modelAnswer.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text('Marking guide', style: theme.textTheme.titleSmall),
                            const SizedBox(height: 4),
                            Text(modelAnswer),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                            spacing: 12,
                            children: [
                                OutlinedButton(onPressed: () => onMarked(false), child: const Text('I missed it')),
                                FilledButton(onPressed: () => onMarked(true), child: const Text('I got it')),
                            ],
                        ),
                    ],
                ),
            ),
        );
    }
}

class _Results extends ConsumerWidget {
    const _Results({required this.records, required this.onAgain, required this.onDone});

    final List<AnswerRecord> records;
    final VoidCallback onAgain;
    final VoidCallback onDone;

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        final theme = Theme.of(context);
        final correct = records.where((record) => record.score >= 0.5).length;
        final course = records.isEmpty ? null : ref.watch(courseProvider(records.first.courseId));
        final byTopic = <String, List<double>>{};
        for (final record in records) {
            byTopic.putIfAbsent(record.topicId, () => []).add(record.score);
        }
        return ListView(
            padding: const EdgeInsets.all(24),
            children: [
                Icon(Icons.emoji_events_outlined, size: 56, color: theme.colorScheme.primary),
                const SizedBox(height: 12),
                Text(
                    '$correct of ${records.length} correct',
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                    'Topics you find hard show up as weak topics and move up your study plan.',
                    textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                for (final MapEntry(key: topicId, value: scores) in byTopic.entries)
                    ListTile(
                        title: Text(course?.topic(topicId)?.title ?? 'Topic'),
                        trailing: Text('${(scores.reduce((a, b) => a + b) / scores.length * 100).round()}%'),
                    ),
                const SizedBox(height: 24),
                FilledButton(onPressed: onAgain, child: const Text('Practise again')),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: onDone, child: const Text('Done')),
            ],
        );
    }
}
