//Week-by-week study plan for the current unit, built from its topics and the exam date

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/empty_state.dart';
import '../../courses/models/course.dart';
import '../../courses/widgets/course_scaffold.dart';
import '../../practice/models/topic_score.dart';
import '../../practice/providers/practice_provider.dart';
import '../models/study_plan.dart';
import '../providers/planner_provider.dart';

class PlannerScreen extends StatelessWidget {
    const PlannerScreen({super.key});

    @override
    Widget build(BuildContext context) {
        return CourseScaffold(
            title: 'Study Plan',
            body: (context, course) => _PlanBody(key: ValueKey(course.id), course: course),
        );
    }
}

class _PlanBody extends ConsumerStatefulWidget {
    const _PlanBody({super.key, required this.course});

    final Course course;

    @override
    ConsumerState<_PlanBody> createState() => _PlanBodyState();
}

class _PlanBodyState extends ConsumerState<_PlanBody> {
    bool _building = false;

    //Asks for the exam date unless one is given, then builds the plan with the current weak topics
    Future<void> _build({DateTime? examDate}) async {
        final course = widget.course;
        final date = examDate ?? await _pickExamDate(course.examDate);
        if (date == null) return;
        setState(() => _building = true);
        try {
            final weak = [for (final score in ref.read(weakTopicsProvider(course.id))) score.topic.id];
            await ref.read(planProvider(course.id).notifier).generate(date, weakTopicIds: weak);
        } catch (error) {
            if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(error))));
            }
        } finally {
            if (mounted) setState(() => _building = false);
        }
    }

    Future<DateTime?> _pickExamDate(DateTime? current) {
        final tomorrow = dateOnly(DateTime.now()).add(const Duration(days: 1));
        final initial = current != null && current.isAfter(tomorrow) ? current : tomorrow.add(const Duration(days: 27));
        return showDatePicker(
            context: context,
            helpText: 'Exam or CAT date',
            initialDate: initial,
            firstDate: tomorrow,
            lastDate: tomorrow.add(const Duration(days: 365)),
        );
    }

    @override
    Widget build(BuildContext context) {
        final course = widget.course;
        final plan = ref.watch(planProvider(course.id));
        final done = ref.watch(planProgressProvider(course.id));
        final weak = ref.watch(weakTopicsProvider(course.id));

        if (course.topics.isEmpty) {
            return EmptyState(
                icon: Icons.account_tree_outlined,
                title: 'No topics yet',
                message: 'Puffin builds your plan from the topics in the course outline. Open the unit to find its topics first.',
                actions: [
                    FilledButton(onPressed: () => context.go('/courses/${course.id}'), child: const Text('Open unit')),
                ],
            );
        }

        if (plan == null) {
            return EmptyState(
                icon: Icons.event_outlined,
                title: 'When is your exam?',
                message: 'Pick the date of your exam or CAT and Puffin will spread the '
                    '${course.topics.length} topics over the weeks you have left.',
                actions: [
                    FilledButton.icon(
                        onPressed: _building ? null : () => _build(),
                        icon: _building ? const _Spinner() : const Icon(Icons.event),
                        label: Text(_building ? 'Building your plan…' : 'Pick exam date'),
                    ),
                ],
            );
        }

        //Weak topics found since the plan was built
        final newWeak = [
            for (final score in weak)
                if (!plan.weakTopicIds.contains(score.topic.id)) score,
        ];
        return ListView(
            padding: const EdgeInsets.all(16),
            children: [
                _PlanHeader(
                    plan: plan,
                    done: plan.items.where((item) => done.contains(item.id)).length,
                    building: _building,
                    onChangeDate: () => _build(),
                ),
                if (newWeak.isNotEmpty)
                    _WeakTopicsBanner(
                        weak: newWeak,
                        building: _building,
                        onRebuild: () => _build(examDate: plan.examDate),
                    ),
                for (final week in plan.weeks)
                    _WeekCard(
                        week: week,
                        done: done,
                        onChanged: (item, value) =>
                            ref.read(planProgressProvider(course.id).notifier).setDone(item.id, value),
                    ),
            ],
        );
    }
}

class _PlanHeader extends StatelessWidget {
    const _PlanHeader({required this.plan, required this.done, required this.building, required this.onChangeDate});

    final StudyPlan plan;
    final int done;
    final bool building;
    final VoidCallback onChangeDate;

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        final total = plan.items.length;
        return Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Row(
                            children: [
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                            Text('Exam · ${formatDay(plan.examDate)}', style: theme.textTheme.titleMedium),
                                            Text(describeDaysLeft(plan.examDate), style: theme.textTheme.bodyMedium),
                                        ],
                                    ),
                                ),
                                TextButton(
                                    onPressed: building ? null : onChangeDate,
                                    child: building ? const _Spinner() : const Text('Change date'),
                                ),
                            ],
                        ),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(value: total == 0 ? 0 : done / total),
                        const SizedBox(height: 8),
                        Text('$done of $total tasks done', style: theme.textTheme.bodySmall),
                    ],
                ),
            ),
        );
    }
}

class _WeakTopicsBanner extends StatelessWidget {
    const _WeakTopicsBanner({required this.weak, required this.building, required this.onRebuild});

    final List<TopicScore> weak;
    final bool building;
    final VoidCallback onRebuild;

    @override
    Widget build(BuildContext context) {
        final colors = Theme.of(context).colorScheme;
        return Card(
            color: colors.tertiaryContainer,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Text(
                            'Practice shows you need more time on '
                            '${weak.map((score) => score.topic.title).join(', ')}. '
                            'Rebuild your plan to move ${weak.length == 1 ? 'it' : 'them'} up.',
                            style: TextStyle(color: colors.onTertiaryContainer),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                            onPressed: building ? null : onRebuild,
                            child: const Text('Rebuild plan'),
                        ),
                    ],
                ),
            ),
        );
    }
}

class _WeekCard extends StatelessWidget {
    const _WeekCard({required this.week, required this.done, required this.onChanged});

    final PlanWeek week;
    final Set<String> done;
    final void Function(PlanItem item, bool done) onChanged;

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        final today = DateTime.now();
        final isThisWeek = week.contains(today);
        final isPast = week.end.isBefore(dateOnly(today));
        return Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
                initiallyExpanded: !isPast,
                shape: const Border(),
                collapsedShape: const Border(),
                title: Row(
                    children: [
                        Text('Week ${week.number}', style: theme.textTheme.titleMedium),
                        if (isThisWeek) ...[
                            const SizedBox(width: 8),
                            Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                    color: theme.colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                    'This week',
                                    style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onPrimaryContainer),
                                ),
                            ),
                        ],
                    ],
                ),
                subtitle: Text(formatRange(week.start, week.end)),
                children: [
                    for (final item in week.items)
                        CheckboxListTile(
                            value: done.contains(item.id),
                            onChanged: (value) => onChanged(item, value ?? false),
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(item.title),
                            subtitle: Text(item.task),
                            secondary: item.weak
                                ? Tooltip(
                                    message: 'Weak topic, moved up',
                                    child: Icon(Icons.trending_up, color: theme.colorScheme.error),
                                )
                                : null,
                        ),
                ],
            ),
        );
    }
}

class _Spinner extends StatelessWidget {
    const _Spinner();

    @override
    Widget build(BuildContext context) =>
        const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2));
}
