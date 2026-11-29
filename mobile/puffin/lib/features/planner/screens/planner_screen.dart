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
            final weak = {for (final score in ref.read(weakTopicsProvider(course.id))) score.topic.id};
            await ref.read(planProvider(course.id).notifier).generate(date, weakTopicIds: weak);
        } catch (error) {
            if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(error))));
            }
        } finally {
            if (mounted) setState(() => _building = false);
        }
    }

    //The server needs at least a day to go and plans at most 52 weeks ahead. It counts days in UTC,
    //which can be a day behind the phone, so the last date leaves a day spare.
    Future<DateTime?> _pickExamDate(DateTime? current) {
        final tomorrow = dateOnly(DateTime.now()).add(const Duration(days: 1));
        final last = tomorrow.add(const Duration(days: 362));
        final fits = current != null && !current.isBefore(tomorrow) && !current.isAfter(last);
        return showDatePicker(
            context: context,
            helpText: 'Exam or CAT date',
            initialDate: fits ? current : tomorrow.add(const Duration(days: 27)),
            firstDate: tomorrow,
            lastDate: last,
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

        if (plan == null) return _NoPlan(course: course, building: _building, onBuild: _build);

        //Weak topics found since the plan was built
        final newWeak = [
            for (final score in weak)
                if (!plan.weakTopicIds.contains(score.topic.id)) score,
        ];
        //Finding topics again gives them new ids, and the exam date can be changed on another phone
        final savedDate = course.examDate;
        final outdated = (savedDate != null && dateOnly(savedDate) != dateOnly(plan.examDate)) ||
            plan.items.any((item) => course.topic(item.topicId) == null);
        final rebuildDate = savedDate ?? plan.examDate;
        return ListView(
            padding: const EdgeInsets.all(16),
            children: [
                _PlanHeader(
                    plan: plan,
                    done: plan.items.where((item) => done.contains(item.id)).length,
                    building: _building,
                    onChangeDate: () => _build(),
                ),
                if (outdated)
                    _Notice(
                        text: 'Your topics or exam date changed since this plan was made.',
                        action: 'Rebuild plan',
                        onAction: _building ? null : () => _build(examDate: rebuildDate),
                    ),
                if (plan.warning != null) _Notice(text: plan.warning!, warning: true),
                if (newWeak.isNotEmpty && !outdated)
                    _Notice(
                        text: 'Practice shows you need more time on ${_titles(newWeak)}. '
                            'Rebuild your plan to move ${newWeak.length == 1 ? 'it' : 'them'} up.',
                        action: 'Rebuild plan',
                        onAction: _building ? null : () => _build(examDate: rebuildDate),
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

    static String _titles(List<TopicScore> scores) => scores.map((score) => score.topic.title).join(', ');
}

//Before the first plan. When the unit already has an exam date, one tap builds the plan.
class _NoPlan extends StatelessWidget {
    const _NoPlan({required this.course, required this.building, required this.onBuild});

    final Course course;
    final bool building;
    final Future<void> Function({DateTime? examDate}) onBuild;

    @override
    Widget build(BuildContext context) {
        final saved = course.examDate;
        final topics = '${course.topics.length} topics';
        final buildLabel = Text(building ? 'Building your plan…' : 'Build plan');
        if (saved != null && daysUntil(saved) >= 1) {
            return EmptyState(
                icon: Icons.event_available_outlined,
                title: 'Build your study plan',
                message: 'Your exam is on ${formatDay(saved)}. Puffin will spread the $topics over the weeks you have left.',
                actions: [
                    FilledButton.icon(
                        onPressed: building ? null : () => onBuild(examDate: saved),
                        icon: building ? const _Spinner() : const Icon(Icons.auto_awesome_outlined),
                        label: buildLabel,
                    ),
                    TextButton(onPressed: building ? null : onBuild, child: const Text('Pick another date')),
                ],
            );
        }
        return EmptyState(
            icon: Icons.event_outlined,
            title: 'When is your exam?',
            message: 'Pick the date of your exam or CAT and Puffin will spread the $topics over the weeks you have left.',
            actions: [
                FilledButton.icon(
                    onPressed: building ? null : onBuild,
                    icon: building ? const _Spinner() : const Icon(Icons.event),
                    label: Text(building ? 'Building your plan…' : 'Pick exam date'),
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

//A note above the weeks, with an optional button. Warnings use the error colours.
class _Notice extends StatelessWidget {
    const _Notice({required this.text, this.action, this.onAction, this.warning = false});

    final String text;
    final String? action;
    final VoidCallback? onAction;
    final bool warning;

    @override
    Widget build(BuildContext context) {
        final colors = Theme.of(context).colorScheme;
        return Card(
            color: warning ? colors.errorContainer : colors.tertiaryContainer,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Text(text, style: TextStyle(color: warning ? colors.onErrorContainer : colors.onTertiaryContainer)),
                        if (action != null) ...[
                            const SizedBox(height: 12),
                            FilledButton.tonal(onPressed: onAction, child: Text(action!)),
                        ],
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
        final colors = theme.colorScheme;
        final today = DateTime.now();
        final isThisWeek = week.contains(today);
        final isPast = week.end.isBefore(dateOnly(today));
        //Review and revision weeks always get their advice. A study week only needs it once it has no topics left.
        final advice = week.kind != WeekKind.study
            ? week.kind.advice
            : week.items.isEmpty
                ? 'Nothing new this week. Catch up on earlier topics or practise.'
                : null;
        return Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
                initiallyExpanded: !isPast,
                shape: const Border(),
                collapsedShape: const Border(),
                title: Row(
                    children: [
                        Text('Week ${week.number}', style: theme.textTheme.titleMedium),
                        if (week.kind != WeekKind.study) ...[
                            const SizedBox(width: 8),
                            _Tag(label: week.kind.label, background: colors.secondaryContainer, foreground: colors.onSecondaryContainer),
                        ],
                        if (isThisWeek) ...[
                            const SizedBox(width: 8),
                            _Tag(label: 'This week', background: colors.primaryContainer, foreground: colors.onPrimaryContainer),
                        ],
                    ],
                ),
                subtitle: Text(formatRange(week.start, week.end)),
                children: [
                    if (advice != null)
                        ListTile(
                            leading: Icon(Icons.lightbulb_outline, color: colors.onSurfaceVariant),
                            title: Text(advice),
                        ),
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
                                    child: Icon(Icons.trending_up, color: colors.error),
                                )
                                : null,
                        ),
                ],
            ),
        );
    }
}

//A small label next to the week number
class _Tag extends StatelessWidget {
    const _Tag({required this.label, required this.background, required this.foreground});

    final String label;
    final Color background;
    final Color foreground;

    @override
    Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)),
        child: Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: foreground)),
    );
}

class _Spinner extends StatelessWidget {
    const _Spinner();

    @override
    Widget build(BuildContext context) =>
        const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2));
}
