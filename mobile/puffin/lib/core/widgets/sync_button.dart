//App bar button that shows how many offline changes are waiting for the server, and sends them on tap

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/sync_service.dart';

class SyncButton extends ConsumerWidget {
    const SyncButton({super.key});

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        final pending = ref.watch(pendingSyncProvider).value ?? 0;
        return IconButton(
            tooltip: pending == 0 ? 'Everything is synced' : '$pending ${_changes(pending)} waiting to sync',
            icon: pending == 0
                ? const Icon(Icons.cloud_done_outlined)
                : Badge.count(count: pending, child: const Icon(Icons.cloud_upload_outlined)),
            onPressed: () async {
                final left = await ref.read(syncServiceProvider).flush();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(left == 0
                        ? 'Everything is synced.'
                        : "Still offline. $left ${_changes(left)} will sync when you're back online."),
                ));
            },
        );
    }

    static String _changes(int count) => count == 1 ? 'change' : 'changes';
}
