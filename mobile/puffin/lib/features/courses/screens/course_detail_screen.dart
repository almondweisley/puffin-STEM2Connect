//One unit: its syllabus map, files and shortcuts to plan, ask and practise

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/empty_state.dart';
import '../models/course.dart';
import '../providers/courses_provider.dart';
import '../widgets/course_files.dart';

class CourseDetailScreen extends ConsumerStatefulWidget {
    const CourseDetailScreen({super.key, required this.courseId});

    final String courseId;

    @override
    ConsumerState<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends ConsumerState<CourseDetailScreen> {
    String? _step;
    double? _progress;

    void _show(String? step, [double? progress]) {
        if (mounted) {
            setState(() {
                _step = step;
                _progress = progress;
            });
        }
    }

    void _message(String text) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }

    void _error(Object error) => _message(describeError(error));

    //Makes this the unit the study tabs work on, then switches tab
    void _open(Course course, String path) {
        ref.read(activeCourseIdProvider.notifier).select(course.id);
        context.go(path);
    }

    Future<void> _findTopics(Course course) async {
        _show('Finding the topics in your outline…');
        try {
            await ref.read(coursesProvider.notifier).findTopics(course);
        } catch (error) {
            _error(error);
        } finally {
            _show(null);
        }
    }

    Future<void> _addFiles(Course course) async {
        final kind = await showModalBottomSheet<FileKind>(
            context: context,
            showDragHandle: true,
            builder: (context) => SafeArea(
                child: ListView(
                    shrinkWrap: true,
                    children: [
                        for (final kind in FileKind.values)
                            ListTile(
                                leading: Icon(fileKindIcon(kind)),
                                title: Text(kind.label),
                                subtitle: Text(fileKindHelp(kind)),
                                onTap: () => Navigator.pop(context, kind),
                            ),
                    ],
                ),
            ),
        );
        if (kind == null) return;
        final files = await pickCourseFiles(kind);
        if (files.isEmpty) return;

        final notifier = ref.read(coursesProvider.notifier);
        var updated = course;
        try {
            for (final (index, file) in files.indexed) {
                final step = 'Uploading ${file.name} (${index + 1} of ${files.length})';
                _show(step, 0);
                updated = await notifier.upload(
                    updated,
                    file,
                    //Once sent, the server reads the file before replying
                    onProgress: (progress) => progress < 1
                        ? _show(step, progress)
                        : _show('Reading ${file.name}… Scanned pages can take a few minutes.'),
                );
            }
            final added = updated.files.sublist(updated.files.length - files.length);
            final failed = added.where((file) => file.status == FileStatus.failed).length;
            //A new outline can change the topics, and a unit without topics gets them from any outline that's ready
            final newOutline = added.any(_readableOutline);
            if (newOutline || (updated.topics.isEmpty && updated.files.any(_readableOutline))) {
                _show('Finding the topics in your outline…');
                await notifier.findTopics(updated);
            }
            if (failed > 0) {
                _message("$failed ${failed == 1 ? "file couldn't" : "files couldn't"} be read. The Files list says why.");
            }
        } catch (error) {
            _error(error);
        } finally {
            _show(null);
        }
    }

    static bool _readableOutline(CourseFile file) => file.kind == FileKind.outline && file.status == FileStatus.ready;

    //Removing is also how a student retries a file the server couldn't read
    Future<void> _removeFile(Course course, CourseFile file) async {
        final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
                title: Text('Remove ${file.name}?'),
                content: Text(file.status == FileStatus.failed
                    ? 'You can upload a fixed copy afterwards.'
                    : 'The tutor and practice questions will stop using it.'),
                actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
                ],
            ),
        );
        if (!(confirmed ?? false)) return;
        _show('Removing ${file.name}…');
        try {
            await ref.read(coursesProvider.notifier).removeFile(course, file);
        } catch (error) {
            _error(error);
        } finally {
            _show(null);
        }
    }

    Future<void> _delete(Course course) async {
        final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
                title: Text('Delete ${course.code.isEmpty ? course.title : course.code}?'),
                content: const Text('This deletes the unit, its files, study plan, tutor chat and practice history.'),
                actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
                ],
            ),
        );
        if (!(confirmed ?? false)) return;
        _show('Deleting…');
        try {
            await ref.read(coursesProvider.notifier).remove(course.id);
            if (mounted) context.go('/courses');
        } catch (error) {
            _error(error);
            _show(null);
        }
    }

    @override
    Widget build(BuildContext context) {
        final course = ref.watch(courseProvider(widget.courseId));
        if (course == null) {
            return Scaffold(
                appBar: AppBar(),
                body: EmptyState(
                    icon: Icons.search_off,
                    title: 'Unit not found',
                    message: 'It may have been deleted.',
                    actions: [
                        FilledButton(onPressed: () => context.go('/courses'), child: const Text('Back to my courses')),
                    ],
                ),
            );
        }

        final theme = Theme.of(context);
        final busy = _step != null;
        final examDate = course.examDate;
        return Scaffold(
            appBar: AppBar(
                title: Text(course.code.isEmpty ? course.title : course.code),
                actions: [
                    PopupMenuButton<void>(
                        enabled: !busy,
                        itemBuilder: (context) => [
                            PopupMenuItem(onTap: () => _delete(course), child: const Text('Delete unit')),
                        ],
                    ),
                ],
            ),
            body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                    if (busy) ...[
                        LinearProgressIndicator(value: _progress),
                        const SizedBox(height: 8),
                        Text(_step!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                    ],
                    Text(course.title, style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 4),
                    Text(examDate == null
                        ? 'No exam date yet. Set one in your study plan.'
                        : 'Exam ${formatDay(examDate)} · ${describeDaysLeft(examDate)}'),
                    const SizedBox(height: 16),
                    Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                            FilledButton.tonalIcon(
                                onPressed: () => _open(course, '/plan'),
                                icon: const Icon(Icons.calendar_month_outlined),
                                label: const Text('Study plan'),
                            ),
                            FilledButton.tonalIcon(
                                onPressed: () => _open(course, '/tutor'),
                                icon: const Icon(Icons.chat_bubble_outline),
                                label: const Text('Ask tutor'),
                            ),
                            FilledButton.tonalIcon(
                                onPressed: () => _open(course, '/practice'),
                                icon: const Icon(Icons.quiz_outlined),
                                label: const Text('Practise'),
                            ),
                        ],
                    ),
                    _SectionHeader(title: 'Syllabus map · ${course.topics.length} topics'),
                    if (course.topics.isEmpty)
                        Card(
                            child: ListTile(
                                title: const Text('No topics found yet'),
                                subtitle: const Text('Puffin finds them in your course outline.'),
                                trailing: FilledButton(
                                    onPressed: busy ? null : () => _findTopics(course),
                                    child: const Text('Find topics'),
                                ),
                            ),
                        )
                    else
                        Card(
                            child: Column(
                                children: [
                                    for (final (index, topic) in course.topics.indexed)
                                        ListTile(
                                            leading: CircleAvatar(radius: 14, child: Text('${index + 1}')),
                                            title: Text(topic.title),
                                            subtitle: topic.summary.isEmpty ? null : Text(topic.summary),
                                        ),
                                ],
                            ),
                        ),
                    _SectionHeader(
                        title: 'Files',
                        action: TextButton.icon(
                            onPressed: busy ? null : () => _addFiles(course),
                            icon: const Icon(Icons.add),
                            label: const Text('Add files'),
                        ),
                    ),
                    Card(
                        child: Column(
                            children: [
                                if (course.files.isEmpty) const ListTile(title: Text('No files uploaded yet')),
                                for (final file in course.files)
                                    _FileTile(file: file, onRemove: busy ? null : () => _removeFile(course, file)),
                            ],
                        ),
                    ),
                ],
            ),
        );
    }
}

//A file and whether the server could read it
class _FileTile extends StatelessWidget {
    const _FileTile({required this.file, required this.onRemove});

    final CourseFile file;
    final VoidCallback? onRemove;

    @override
    Widget build(BuildContext context) {
        final colors = Theme.of(context).colorScheme;
        final details = file.pages > 0 ? '${file.kind.label} · ${file.pages} pages' : file.kind.label;
        final (icon, subtitle) = switch (file.status) {
            FileStatus.ready => (Icon(fileKindIcon(file.kind)), Text(details)),
            FileStatus.processing => (
                Icon(Icons.hourglass_top, color: colors.onSurfaceVariant),
                Text('$details · still being read'),
            ),
            FileStatus.failed => (
                Icon(Icons.error_outline, color: colors.error),
                Text(
                    file.error.isEmpty ? "Couldn't be read. Remove it and upload it again." : file.error,
                    style: TextStyle(color: colors.error),
                ),
            ),
        };
        return ListTile(
            leading: icon,
            title: Text(file.name, overflow: TextOverflow.ellipsis),
            subtitle: subtitle,
            trailing: IconButton(tooltip: 'Remove file', icon: const Icon(Icons.delete_outline), onPressed: onRemove),
        );
    }
}

class _SectionHeader extends StatelessWidget {
    const _SectionHeader({required this.title, this.action});

    final String title;
    final Widget? action;

    @override
    Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 24, 0, 8),
        child: Row(
            children: [
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
                ?action,
            ],
        ),
    );
}
