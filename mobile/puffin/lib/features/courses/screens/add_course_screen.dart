//Create a unit and upload its course pack: the outline, lecture notes and past papers

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../data/courses_repository.dart';
import '../models/course.dart';
import '../providers/courses_provider.dart';
import '../widgets/course_files.dart';

class AddCourseScreen extends ConsumerStatefulWidget {
    const AddCourseScreen({super.key});

    @override
    ConsumerState<AddCourseScreen> createState() => _AddCourseScreenState();
}

class _AddCourseScreenState extends ConsumerState<AddCourseScreen> {
    final _form = GlobalKey<FormState>();
    final _code = TextEditingController();
    final _title = TextEditingController();
    final _files = <UploadFile>[];
    //Kept across retries, so a failed upload doesn't create the unit twice or resend finished files
    Course? _course;
    final _uploaded = <UploadFile>{};
    String? _step;
    double? _progress;
    String? _error;

    bool get _busy => _step != null;

    @override
    void dispose() {
        _code.dispose();
        _title.dispose();
        super.dispose();
    }

    Future<void> _pick(FileKind kind) async {
        final picked = await pickCourseFiles(kind);
        if (picked.isEmpty || !mounted) return;
        setState(() {
            //Only one outline: a new pick replaces one that hasn't been uploaded yet
            if (kind == FileKind.outline) {
                _files.removeWhere((file) => file.kind == FileKind.outline && !_uploaded.contains(file));
            }
            _files.addAll(picked);
            _error = null;
        });
    }

    void _show(String step, [double? progress]) {
        if (mounted) {
            setState(() {
                _step = step;
                _progress = progress;
            });
        }
    }

    //Once a file is sent, the server reads it before replying, which takes longer for scanned pages
    void _showUpload(String step, UploadFile file, double progress) => progress < 1
        ? _show(step, progress)
        : _show('Reading ${file.name}… Scanned pages can take a few minutes.');

    Future<void> _submit() async {
        if (!_form.currentState!.validate()) return;
        if (_files.isEmpty) {
            setState(() => _error = 'Add your course outline or some lecture notes first.');
            return;
        }
        final notifier = ref.read(coursesProvider.notifier);
        setState(() => _error = null);
        try {
            _show('Creating the unit…');
            var course = _course ??= await notifier.create(code: _code.text.trim(), title: _title.text.trim());
            final waiting = [
                for (final file in _files)
                    if (!_uploaded.contains(file)) file,
            ];
            for (final (index, file) in waiting.indexed) {
                final step = 'Uploading ${file.name} (${index + 1} of ${waiting.length})';
                _show(step, 0);
                course = await notifier.upload(course, file, onProgress: (progress) => _showUpload(step, file, progress));
                _course = course;
                _uploaded.add(file);
            }
            //Topics come from the outline, so only ask once the server has read one
            final outlineReady = course.files.any((file) => file.kind == FileKind.outline && file.status == FileStatus.ready);
            if (outlineReady && course.topics.isEmpty) {
                _show('Finding the topics in your outline…');
                course = await notifier.findTopics(course);
            }
            ref.read(activeCourseIdProvider.notifier).select(course.id);
            if (!mounted) return;
            final failed = course.files.where((file) => file.status == FileStatus.failed).length;
            if (failed > 0) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text("$failed ${failed == 1 ? "file couldn't" : "files couldn't"} be read. The Files list says why."),
                ));
            }
            context.go('/courses/${course.id}');
        } catch (error) {
            if (mounted) {
                setState(() {
                    _step = null;
                    _error = describeError(error);
                });
            }
        }
    }

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        final detailsLocked = _busy || _course != null;
        return Scaffold(
            appBar: AppBar(title: const Text('Add a unit')),
            body: Form(
                key: _form,
                child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                        TextFormField(
                            controller: _code,
                            enabled: !detailsLocked,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                                labelText: 'Unit code',
                                hintText: 'e.g. MAT 121',
                                border: OutlineInputBorder(),
                            ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                            controller: _title,
                            enabled: !detailsLocked,
                            textCapitalization: TextCapitalization.words,
                            validator: (value) => (value ?? '').trim().isEmpty ? 'Enter the unit name' : null,
                            decoration: const InputDecoration(
                                labelText: 'Unit name',
                                hintText: 'e.g. Calculus I',
                                border: OutlineInputBorder(),
                            ),
                        ),
                        const SizedBox(height: 24),
                        Text('Course pack', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text('PDFs, or photos of your notes.', style: theme.textTheme.bodySmall),
                        const SizedBox(height: 8),
                        for (final kind in FileKind.values)
                            _FileGroup(
                                kind: kind,
                                files: [
                                    for (final file in _files)
                                        if (file.kind == kind) file,
                                ],
                                uploaded: _uploaded,
                                onAdd: _busy ? null : () => _pick(kind),
                                onRemove: _busy ? null : (file) => setState(() => _files.remove(file)),
                            ),
                        const SizedBox(height: 8),
                        const _PrivacyNote(),
                        if (_error != null) ...[
                            const SizedBox(height: 16),
                            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                        ],
                        const SizedBox(height: 16),
                        if (_busy) ...[
                            LinearProgressIndicator(value: _progress),
                            const SizedBox(height: 8),
                            Text(_step!, textAlign: TextAlign.center),
                        ] else
                            FilledButton.icon(
                                onPressed: _submit,
                                icon: const Icon(Icons.cloud_upload_outlined),
                                label: Text(_course == null ? 'Upload and find topics' : 'Try again'),
                            ),
                    ],
                ),
            ),
        );
    }
}

class _FileGroup extends StatelessWidget {
    const _FileGroup({
        required this.kind,
        required this.files,
        required this.uploaded,
        required this.onAdd,
        required this.onRemove,
    });

    final FileKind kind;
    final List<UploadFile> files;
    final Set<UploadFile> uploaded;
    final VoidCallback? onAdd;
    final void Function(UploadFile file)? onRemove;

    @override
    Widget build(BuildContext context) {
        return Card(
            child: Column(
                children: [
                    ListTile(
                        leading: Icon(fileKindIcon(kind)),
                        title: Text(kind.label),
                        subtitle: Text(fileKindHelp(kind)),
                        trailing: TextButton.icon(
                            onPressed: onAdd,
                            icon: const Icon(Icons.add),
                            label: const Text('Add'),
                        ),
                    ),
                    for (final file in files)
                        ListTile(
                            dense: true,
                            leading: Icon(uploaded.contains(file) ? Icons.check_circle : Icons.attach_file),
                            title: Text(file.name, overflow: TextOverflow.ellipsis),
                            subtitle: Text(formatFileSize(file.size)),
                            trailing: uploaded.contains(file) || onRemove == null
                                ? null
                                : IconButton(
                                    tooltip: 'Remove',
                                    icon: const Icon(Icons.close),
                                    onPressed: () => onRemove!(file),
                                ),
                        ),
                ],
            ),
        );
    }
}

class _PrivacyNote extends StatelessWidget {
    const _PrivacyNote();

    @override
    Widget build(BuildContext context) {
        final colors = Theme.of(context).colorScheme;
        return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                    Icon(Icons.lock_outline, size: 20, color: colors.onSurfaceVariant),
                    const SizedBox(width: 12),
                    const Expanded(
                        child: Text(
                            'Your files are sent to the Puffin server and to an AI provider (Google Gemini) '
                            'so Puffin can read them. They stay private to you. '
                            "Only upload material you're allowed to use.",
                        ),
                    ),
                ],
            ),
        );
    }
}
