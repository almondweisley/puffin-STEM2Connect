//Creating an account. The student must accept the AI notice, because their notes are sent to an AI provider.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../providers/auth_provider.dart';

class SignUpScreen extends ConsumerStatefulWidget {
    const SignUpScreen({super.key});

    @override
    ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
    //The backend uses Django's password checks, which start at 8 characters
    static const minPasswordLength = 8;
    //What the backend calls each part of the form
    static const _formFields = {'email', 'password', 'university', 'accepted_ai_notice'};

    final _form = GlobalKey<FormState>();
    final _email = TextEditingController();
    final _password = TextEditingController();
    final _university = TextEditingController();
    bool _acceptedNotice = false;
    bool _noticeMissing = false;
    bool _busy = false;
    bool _showPassword = false;
    //The server's checks, shown under the field they are about
    Map<String, String> _serverErrors = const {};
    String? _error;

    @override
    void dispose() {
        _email.dispose();
        _password.dispose();
        _university.dispose();
        super.dispose();
    }

    Future<void> _submit() async {
        if (_busy) return;
        final valid = _form.currentState!.validate();
        setState(() => _noticeMissing = !_acceptedNotice);
        if (!valid || !_acceptedNotice) return;
        setState(() {
            _busy = true;
            _error = null;
            _serverErrors = const {};
        });
        try {
            await ref.read(authProvider.notifier).signUp(
                email: _email.text,
                password: _password.text,
                university: _university.text,
            );
        } catch (error) {
            if (mounted) {
                final byField = fieldErrors(error);
                //A message about a field the form doesn't show goes next to the button instead
                final unshown = byField.entries.where((entry) => !_formFields.contains(entry.key)).firstOrNull;
                setState(() {
                    _serverErrors = byField;
                    _error = byField.isEmpty
                        ? describeError(error)
                        : unshown?.value ?? 'Some details need fixing. See the messages above.';
                });
            }
        } finally {
            if (mounted) setState(() => _busy = false);
        }
    }

    //Editing a field hides the server's old message about it
    void _edited(String field) {
        if (_serverErrors.containsKey(field)) setState(() => _serverErrors = {..._serverErrors}..remove(field));
    }

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        return Scaffold(
            appBar: AppBar(
                title: const Text('Create an account'),
                leading: BackButton(onPressed: _busy ? null : () => context.go('/sign-in')),
            ),
            body: SafeArea(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Form(
                            key: _form,
                            child: AutofillGroup(
                                //Not a ListView: that drops fields scrolled off screen, and the form only checks fields that exist
                                child: SingleChildScrollView(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                            TextFormField(
                                                controller: _email,
                                                enabled: !_busy,
                                                keyboardType: TextInputType.emailAddress,
                                                autofillHints: const [AutofillHints.email],
                                                textInputAction: TextInputAction.next,
                                                onChanged: (_) => _edited('email'),
                                                forceErrorText: _serverErrors['email'],
                                                validator: (value) => (value ?? '').contains('@') ? null : 'Enter your email address',
                                                decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                                            ),
                                            const SizedBox(height: 12),
                                            TextFormField(
                                                controller: _password,
                                                enabled: !_busy,
                                                obscureText: !_showPassword,
                                                autofillHints: const [AutofillHints.newPassword],
                                                textInputAction: TextInputAction.next,
                                                onChanged: (_) => _edited('password'),
                                                forceErrorText: _serverErrors['password'],
                                                validator: (value) => (value ?? '').length < minPasswordLength
                                                    ? 'Use at least $minPasswordLength characters'
                                                    : null,
                                                decoration: InputDecoration(
                                                    labelText: 'Password',
                                                    helperText: 'At least $minPasswordLength characters, not only numbers',
                                                    border: const OutlineInputBorder(),
                                                    suffixIcon: IconButton(
                                                        tooltip: _showPassword ? 'Hide password' : 'Show password',
                                                        icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                                        onPressed: () => setState(() => _showPassword = !_showPassword),
                                                    ),
                                                ),
                                            ),
                                            const SizedBox(height: 12),
                                            TextFormField(
                                                controller: _university,
                                                enabled: !_busy,
                                                textCapitalization: TextCapitalization.words,
                                                textInputAction: TextInputAction.done,
                                                onChanged: (_) => _edited('university'),
                                                forceErrorText: _serverErrors['university'],
                                                validator: (value) => (value ?? '').trim().isEmpty ? 'Enter your university' : null,
                                                decoration: const InputDecoration(
                                                    labelText: 'University',
                                                    hintText: 'e.g. University of Nairobi',
                                                    border: OutlineInputBorder(),
                                                ),
                                            ),
                                            const SizedBox(height: 20),
                                            _AiNotice(
                                                accepted: _acceptedNotice,
                                                missing: _noticeMissing || _serverErrors.containsKey('accepted_ai_notice'),
                                                onChanged: _busy
                                                    ? null
                                                    : (value) => setState(() {
                                                        _acceptedNotice = value;
                                                        if (value) _noticeMissing = false;
                                                    }),
                                            ),
                                            if (_error != null) ...[
                                                const SizedBox(height: 12),
                                                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                                            ],
                                            const SizedBox(height: 24),
                                            FilledButton(
                                                onPressed: _busy ? null : _submit,
                                                child: _busy
                                                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                                    : const Text('Create account'),
                                            ),
                                            const SizedBox(height: 8),
                                            TextButton(
                                                onPressed: _busy ? null : () => context.go('/sign-in'),
                                                child: const Text('Already have an account? Sign in'),
                                            ),
                                        ],
                                    ),
                                ),
                            ),
                        ),
                    ),
                ),
            ),
        );
    }
}

//What happens to the student's files, which they must agree to before the account is made
class _AiNotice extends StatelessWidget {
    const _AiNotice({required this.accepted, required this.missing, required this.onChanged});

    final bool accepted;
    final bool missing;
    final ValueChanged<bool>? onChanged;

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        //A Material, not a coloured Container, so the checkbox row can draw its tap ripple
        return Material(
            color: colors.surfaceContainerHighest,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: missing ? BorderSide(color: colors.error) : BorderSide.none,
            ),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                    Row(
                        children: [
                            Icon(Icons.smart_toy_outlined, size: 20, color: colors.onSurfaceVariant),
                            const SizedBox(width: 8),
                            Text('How Puffin uses AI', style: theme.textTheme.titleSmall),
                        ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                        'Puffin sends the notes and papers you upload, and the questions you ask, '
                        'to an AI provider (Google Gemini) so it can read them and write answers. '
                        'Your files stay private to your account. AI answers can be wrong, so check them against your notes.',
                    ),
                    CheckboxListTile(
                        value: accepted,
                        onChanged: onChanged == null ? null : (value) => onChanged!(value ?? false),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text('I understand and agree'),
                        subtitle: missing
                            ? Text('Tick this to create your account', style: TextStyle(color: colors.error))
                            : null,
                    ),
                ],
                ),
            ),
        );
    }
}
