import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../../../core/storage/sync_service.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/sync_button.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/course.dart';
import '../providers/courses_provider.dart';

class CoursesScreen extends ConsumerWidget {
    const CoursesScreen({super.key});

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        final courses = ref.watch(coursesProvider);
        final list = courses.value;
        final activeId = ref.watch(activeCourseProvider)?.id;

        final Widget body;
        if (list != null && list.isNotEmpty) {
            body = RefreshIndicator(
                onRefresh: ref.read(coursesProvider.notifier).refresh,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),//Room for the add button
                    children: [
                        for (final course in list) _CourseCard(course: course, active: course.id == activeId),
                    ],
                ),
            );
        } else if (list != null) {
            body = EmptyState(
                icon: Icons.school_outlined,
                title: 'Add your first unit',
                message: 'Upload the course outline, lecture notes and past papers for a unit. '
                    'Puffin turns them into a study plan, a tutor that answers from your notes, '
                    'and practice quizzes.',
                actions: [
                    FilledButton.icon(
                        onPressed: () => context.go('/courses/new'),
                        icon: const Icon(Icons.add),
                        label: const Text('Add a unit'),
                    ),
                ],
            );
        } else if (courses.hasError) {
            body = EmptyState(
                icon: Icons.cloud_off_outlined,
                title: "Can't load your units",
                message: describeError(courses.error!),
                actions: [
                    FilledButton(onPressed: () => ref.invalidate(coursesProvider), child: const Text('Try again')),
                ],
            );
        } else {
            body = const Center(child: CircularProgressIndicator());
        }

        return Scaffold(
            appBar: AppBar(
                title: const Text('My Courses'),
                actions: const [SyncButton(), _AccountMenu()],
            ),
            floatingActionButton: list != null && list.isNotEmpty
                ? FloatingActionButton.extended(
                    onPressed: () => context.go('/courses/new'),
                    icon: const Icon(Icons.add),
                    label: const Text('Add unit'),
                )
                : null,
            body: body,
        );
    }
}

//Who is signed in, and signing out
class _AccountMenu extends ConsumerWidget {
    const _AccountMenu();

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        final account = ref.watch(authProvider);
        return PopupMenuButton<void>(
            tooltip: 'Account',
            icon: const Icon(Icons.account_circle_outlined),
            itemBuilder: (context) => [
                PopupMenuItem(
                    enabled: false,
                    child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(account?.email ?? 'Signed in'),
                        subtitle: account == null || account.university.isEmpty ? null : Text(account.university),
                    ),
                ),
                const PopupMenuDivider(),
                PopupMenuItem(onTap: () => _signOut(context, ref), child: const Text('Sign out')),
            ],
        );
    }

    Future<void> _signOut(BuildContext context, WidgetRef ref) async {
        final pending = ref.read(pendingSyncProvider).value ?? 0;
        final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
                title: const Text('Sign out?'),
                content: Text(
                    'This removes everything Puffin saved on this phone. Your units come back when you sign in again, '
                    'but tutor chats, ticked-off tasks and practice history are only kept on this phone.'
                    '${pending == 0 ? '' : ' $pending ${pending == 1 ? "change hasn't" : "changes haven't"} synced yet.'}',
                ),
                actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sign out')),
                ],
            ),
        );
        if (confirmed ?? false) await ref.read(authProvider.notifier).signOut();
    }
}

class _CourseCard extends ConsumerWidget {
    const _CourseCard({required this.course, required this.active});

    final Course course;
    //The unit the Plan, Tutor and Practice tabs are showing
    final bool active;

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        final examDate = course.examDate;
        final details = [
            '${course.topics.length} topics',
            '${course.files.length} files',
            if (examDate != null) 'Exam ${describeDaysLeft(examDate).toLowerCase()}',
        ];
        return Card(
            child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: CircleAvatar(child: Icon(active ? Icons.menu_book : Icons.menu_book_outlined)),
                title: Text(course.displayName),
                subtitle: Text(details.join(' · ')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                    ref.read(activeCourseIdProvider.notifier).select(course.id);
                    context.go('/courses/${course.id}');
                },
            ),
        );
    }
}
