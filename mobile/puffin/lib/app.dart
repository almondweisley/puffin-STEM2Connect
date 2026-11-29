//lib/app.dart
//Root widget- connects the theme and the router

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/storage/sync_service.dart';
import 'core/theme/app_theme.dart';

class PuffinApp extends ConsumerWidget {
    const PuffinApp({super.key});

    @override
    Widget build(BuildContext context, WidgetRef ref) {
        //Starts sending anything saved offline as soon as the app opens
        ref.watch(syncServiceProvider);

        return MaterialApp.router(
            title: "Puffin",
            debugShowCheckedModeBanner: false, //Hides the debug ribbon
            theme: AppTheme.light,
            routerConfig: ref.watch(routerProvider),
        );
    }
}
