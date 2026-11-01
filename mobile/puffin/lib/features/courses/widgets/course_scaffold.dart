//Scaffold for the tabs that work on one course: Plan, Tutor and Practice.
//Shows the current course with a switcher, or a prompt to add a unit when there are none.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../../../core/widgets/empty_state.dart';
import '../models/course.dart';
import '../providers/courses_provider.dart';

class CourseScaffold extends ConsumerWidget {
    const CourseScaffold({super.key, required this.title, required this.body, this.actions});

    final String title;
    final Widget Function(BuildContext context, Course course) body;
    final List<Widget> Function(Course course)? actions;

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        final courses = ref.watch(coursesProvider);
        final course = ref.watch(activeCourseProvider);
        return Scaffold(
            appBar: AppBar(
                title: Text(title),
                actions: course == null ? null : actions?.call(course),
                bottom: course == null
                    ? null
                    : PreferredSize(
                        preferredSize: const Size.fromHeight(48),
                        child: _CourseSwitcher(current: course, courses: courses.value ?? const []),
                    ),
            ),
            body: switch ((course, courses)) {
                (final Course course, _) => body(context, course),
                (_, AsyncError(:final error)) => EmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: "Can't load your units",
                    message: describeError(error),
                    actions: [
                        FilledButton(onPressed: () => ref.invalidate(coursesProvider), child: const Text('Try again')),
                    ],
                ),
                (_, AsyncLoading()) => const Center(child: CircularProgressIndicator()),
                _ => EmptyState(
                    icon: Icons.menu_book_outlined,
                    title: 'No units yet',
                    message: 'Add a unit with its course outline and lecture notes first.',
                    actions: [
                        FilledButton(onPressed: () => context.go('/courses/new'), child: const Text('Add a unit')),
                    ],
                ),
            },
        );
    }
}

class _CourseSwitcher extends ConsumerWidget {
    const _CourseSwitcher({required this.current, required this.courses});

    final Course current;
    final List<Course> courses;

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        final label = Text(current.displayName, overflow: TextOverflow.ellipsis);
        return Align(
            alignment: Alignment.centerLeft,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: courses.length < 2
                    ? Chip(avatar: const Icon(Icons.menu_book_outlined, size: 18), label: label)
                    : ActionChip(
                        avatar: const Icon(Icons.menu_book_outlined, size: 18),
                        label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [Flexible(child: label), const Icon(Icons.arrow_drop_down, size: 20)],
                        ),
                        tooltip: 'Switch unit',
                        onPressed: () => _pick(context, ref),
                    ),
            ),
        );
    }

    Future<void> _pick(BuildContext context, WidgetRef ref) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
            child: ListView(
                shrinkWrap: true,
                children: [
                    for (final course in courses)
                        ListTile(
                            leading: Icon(course.id == current.id ? Icons.check_circle : Icons.circle_outlined),
                            title: Text(course.displayName),
                            onTap: () {
                                ref.read(activeCourseIdProvider.notifier).select(course.id);
                                Navigator.pop(sheetContext);
                            },
                        ),
                ],
            ),
        ),
    );
}
