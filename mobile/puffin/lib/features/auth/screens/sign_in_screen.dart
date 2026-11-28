//Signing in with the email and password the student registered with

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../providers/auth_provider.dart';

class SignInScreen extends ConsumerStatefulWidget {
    const SignInScreen({super.key});

    @override
    ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
    final _form = GlobalKey<FormState>();
    final _email = TextEditingController();
    final _password = TextEditingController();
    bool _busy = false;
    bool _showPassword = false;
    String? _error;

    @override
    void dispose() {
        _email.dispose();
        _password.dispose();
        super.dispose();
    }

    Future<void> _submit() async {
        if (_busy || !_form.currentState!.validate()) return;
        setState(() {
            _busy = true;
            _error = null;
        });
        try {
            //Once the login is saved, the router opens My Courses
            await ref.read(authProvider.notifier).signIn(email: _email.text, password: _password.text);
        } catch (error) {
            if (mounted) setState(() => _error = _describe(error));
        } finally {
            if (mounted) setState(() => _busy = false);
        }
    }

    //A 401 here means a wrong email or password, not a login that ran out
    String _describe(Object error) => error is DioException && error.response?.statusCode == 401
        ? "That email and password don't match an account."
        : describeError(error);

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        return Scaffold(
            body: SafeArea(
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Form(
                            key: _form,
                            child: AutofillGroup(
                                //Not a ListView: on a small screen with the keyboard up, it would drop the
                                //fields scrolled off screen, and the form only checks fields that exist
                                child: SingleChildScrollView(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                            Icon(Icons.school_outlined, size: 56, color: theme.colorScheme.primary),
                                            const SizedBox(height: 12),
                                            Text('Puffin', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                                            const SizedBox(height: 4),
                                            const Text('Sign in to see your units, plans and practice.', textAlign: TextAlign.center),
                                            const SizedBox(height: 32),
                                            TextFormField(
                                                controller: _email,
                                                enabled: !_busy,
                                                keyboardType: TextInputType.emailAddress,
                                                autofillHints: const [AutofillHints.email],
                                                textInputAction: TextInputAction.next,
                                                validator: (value) => (value ?? '').trim().isEmpty ? 'Enter your email' : null,
                                                decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                                            ),
                                            const SizedBox(height: 12),
                                            TextFormField(
                                                controller: _password,
                                                enabled: !_busy,
                                                obscureText: !_showPassword,
                                                autofillHints: const [AutofillHints.password],
                                                textInputAction: TextInputAction.done,
                                                onFieldSubmitted: (_) => _submit(),
                                                validator: (value) => (value ?? '').isEmpty ? 'Enter your password' : null,
                                                decoration: InputDecoration(
                                                    labelText: 'Password',
                                                    border: const OutlineInputBorder(),
                                                    suffixIcon: IconButton(
                                                        tooltip: _showPassword ? 'Hide password' : 'Show password',
                                                        icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                                        onPressed: () => setState(() => _showPassword = !_showPassword),
                                                    ),
                                                ),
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
                                                    : const Text('Sign in'),
                                            ),
                                            const SizedBox(height: 8),
                                            TextButton(
                                                onPressed: _busy ? null : () => context.go('/sign-up'),
                                                child: const Text('New to Puffin? Create an account'),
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
