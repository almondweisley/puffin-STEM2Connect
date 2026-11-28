//A centred icon, message and optional buttons for screens with nothing to show yet

import 'package:flutter/material.dart';

class EmptyState extends StatelessWidget {
    const EmptyState({
        super.key,
        required this.icon,
        required this.title,
        required this.message,
        this.actions = const [],
    });

    final IconData icon;
    final String title;
    final String message;
    final List<Widget> actions;

    @override
    Widget build(BuildContext context) {
        final theme = Theme.of(context);
        return Center(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                        Icon(icon, size: 56, color: theme.colorScheme.primary),
                        const SizedBox(height: 16),
                        Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        Text(
                            message,
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            textAlign: TextAlign.center,
                        ),
                        if (actions.isNotEmpty) ...[
                            const SizedBox(height: 24),
                            Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.center, children: actions),
                        ],
                    ],
                ),
            ),
        );
    }
}
