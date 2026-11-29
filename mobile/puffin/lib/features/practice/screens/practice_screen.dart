//Quizzes, flashcards and the weak-topics view for the current unit

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/empty_state.dart';
import '../../courses/models/course.dart';
import '../../courses/widgets/course_scaffold.dart';
import '../models/topic_score.dart';
import '../providers/practice_provider.dart';

class PracticeScreen extends StatelessWidget {
    const PracticeScreen({super.key});

    @override
    Widget build(BuildContext context) {
        return CourseScaffold(
            title: 'Practice',
            body: (context, course) => _PracticeBody(course: course),
        );
    }
}

class _PracticeBody extends ConsumerWidget {
    const _PracticeBody({required this.course});

    final Course course;

    //Questions are written for one topic at a time
    void _startQuiz(BuildContext context, String topicId) => context.go(Uri(
        path: '/practice/quiz',
        queryParameters: {'course': course.id, 'topic': topicId},
    ).toString());

    //The weakest topic, or else the one practised least (the earliest in the syllabus on a tie)
    Topic _quickTopic(List<TopicScore> scores, List<TopicScore> weak) => weak.isNotEmpty
        ? weak.first.topic
        : scores.reduce((least, score) => score.answered < least.answered ? score : least).topic;

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        if (course.topics.isEmpty) {
            return EmptyState(
                icon: Icons.account_tree_outlined,
                title: 'No topics yet',
                message: 'Practice questions are written per topic. Open the unit to find its topics first.',
                actions: [
                    FilledButton(onPressed: () => context.go('/courses/${course.id}'), child: const Text('Open unit')),
                ],
            );
        }

        final theme = Theme.of(context);
        final scores = ref.watch(topicScoresProvider(course.id));
        final weak = ref.watch(weakTopicsProvider(course.id));
        final practised = scores.any((score) => score.answered > 0);
        return ListView(
            padding: const EdgeInsets.all(16),
            children: [
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                Text('Quick quiz', style: theme.textTheme.titleMedium),
                                const SizedBox(height: 4),
                                Text(
                                    'New questions on ${weak.isNotEmpty ? 'your weakest topic' : "the topic you've practised least"}, '
                                    'written from your notes in the style of your past papers.',
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                    spacing: 12,
                                    runSpacing: 8,
                                    children: [
                                        FilledButton.icon(
                                            onPressed: () => _startQuiz(context, _quickTopic(scores, weak).id),
                                            icon: const Icon(Icons.play_arrow),
                                            label: const Text('Start quiz'),
                                        ),
                                        OutlinedButton.icon(
                                            onPressed: () => context.go('/practice/flashcards?course=${course.id}'),
                                            icon: const Icon(Icons.style_outlined),
                                            label: const Text('Flashcards'),
                                        ),
                                    ],
                                ),
                            ],
                        ),
                    ),
                ),
                const _SectionTitle('Weak topics'),
                if (weak.isEmpty)
                    Card(
                        child: ListTile(
                            leading: const Icon(Icons.insights_outlined),
                            title: Text(practised
                                ? 'No weak topics right now. Keep practising to stay on top.'
                                : 'Answer a few questions and the topics you find hard will show up here.'),
                        ),
                    )
                else
                    for (final score in weak)
                        _TopicTile(score: score, onPractise: () => _startQuiz(context, score.topic.id)),
                const _SectionTitle('All topics'),
                for (final score in scores)
                    _TopicTile(score: score, onPractise: () => _startQuiz(context, score.topic.id)),
            ],
        );
    }
}

class _SectionTitle extends StatelessWidget {
    const _SectionTitle(this.text);

    final String text;

    @override
    Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    );
}

class _TopicTile extends StatelessWidget {
    const _TopicTile({required this.score, required this.onPractise});

    final TopicScore score;
    final VoidCallback onPractise;

    @override
    Widget build(BuildContext context) {
        final colors = Theme.of(context).colorScheme;
        return Card(
            child: ListTile(
                title: Text(score.topic.title),
                subtitle: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            LinearProgressIndicator(
                                value: score.answered == 0 ? 0 : score.average,
                                color: score.isWeak ? colors.error : null,
                            ),
                            const SizedBox(height: 4),
                            Text(score.answered == 0
                                ? 'Not practised yet'
                                : '${(score.average * 100).round()}% on recent answers · ${score.answered} answered'),
                        ],
                    ),
                ),
                trailing: IconButton(
                    tooltip: 'Practise this topic',
                    icon: const Icon(Icons.play_circle_outline),
                    onPressed: onPractise,
                ),
            ),
        );
    }
}
