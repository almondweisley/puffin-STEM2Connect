//The signed-in student's account: who they are, their university, which they can change, and signing out

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/storage/sync_service.dart';
import '../providers/auth_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
    const ProfileScreen({super.key});

    @override
    ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
    final _form = GlobalKey<FormState>();
    late final TextEditingController _university;
    bool _busy = false;
    //The server's check on the university, shown under the field
    String? _serverError;
    String? _error;

    @override
    void initState() {
        super.initState();
        //Shows the phone's copy straight away, then the server's once it arrives
        _university = TextEditingController(text: ref.read(authProvider)?.university ?? '');
        unawaited(ref.read(authProvider.notifier).loadAccount());
    }

    @override
    void dispose() {
        _university.dispose();
        super.dispose();
    }

    bool get _changed => _university.text.trim() != (ref.read(authProvider)?.university ?? '');

    Future<void> _save() async {
        if (_busy || !_changed || !_form.currentState!.validate()) return;
        setState(() {
            _busy = true;
            _error = null;
            _serverError = null;
        });
        try {
            await ref.read(authProvider.notifier).updateUniversity(_university.text);
            if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('University saved.')));
            }
        } catch (error) {
            if (mounted) {
                final serverError = fieldErrors(error)['university'];
                setState(() {
                    _serverError = serverError;
                    _error = serverError == null ? describeError(error) : null;
                });
            }
        } finally {
            if (mounted) setState(() => _busy = false);
        }
    }

    Future<void> _signOut() async {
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
        //The router sends the student to the sign in screen once the tokens are gone
        if ((confirmed ?? false) && mounted) await ref.read(authProvider.notifier).signOut();
    }

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        final account = ref.watch(authProvider);
        //Fills in the server's university when it arrives, unless the student has started typing
        ref.listen(authProvider, (previous, next) {
            if (_university.text == (previous?.university ?? '')) _university.text = next?.university ?? '';
        });
        final email = account?.email ?? '';

        return Scaffold(
            appBar: AppBar(title: const Text('Profile')),
            body: SafeArea(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Form(
                            key: _form,
                            child: SingleChildScrollView(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                        Center(
                                            child: CircleAvatar(
                                                radius: 36,
                                                child: Text(
                                                    email.isEmpty ? '?' : email[0].toUpperCase(),
                                                    style: theme.textTheme.headlineMedium,
                                                ),
                                            ),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(email, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
                                        const SizedBox(height: 4),
                                        Text(
                                            'You sign in with this email.',
                                            style: theme.textTheme.bodySmall,
                                            textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 32),
                                        TextFormField(
                                            controller: _university,
                                            enabled: !_busy,
                                            textCapitalization: TextCapitalization.words,
                                            textInputAction: TextInputAction.done,
                                            //Rebuilds so the Save button turns on once something changes
                                            onChanged: (_) => setState(() => _serverError = null),
                                            onFieldSubmitted: (_) => _save(),
                                            forceErrorText: _serverError,
                                            validator: (value) => (value ?? '').trim().isEmpty ? 'Enter your university' : null,
                                            decoration: const InputDecoration(
                                                labelText: 'University',
                                                hintText: 'e.g. University of Nairobi',
                                                border: OutlineInputBorder(),
                                            ),
                                        ),
                                        if (_error != null) ...[
                                            const SizedBox(height: 12),
                                            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                                        ],
                                        const SizedBox(height: 16),
                                        FilledButton(
                                            onPressed: _busy || !_changed ? null : _save,
                                            child: _busy
                                                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                                : const Text('Save'),
                                        ),
                                        const SizedBox(height: 32),
                                        const Divider(),
                                        const SizedBox(height: 16),
                                        OutlinedButton.icon(
                                            onPressed: _busy ? null : _signOut,
                                            style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.error),
                                            icon: const Icon(Icons.logout),
                                            label: const Text('Sign out'),
                                        ),
                                    ],
                                ),
                            ),
                        ),
                    ),
                ),
            ),
        );
    }
}
