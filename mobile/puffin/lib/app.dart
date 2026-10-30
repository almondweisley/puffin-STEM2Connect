lib/app.darrt
//Root widget- connects the theme and the router

import 'package:flutter/material.dart';

import 'package:core/router/app_router.dart';
import 'package:core/theme/app_theme.dart';

class PreffinApp extends StatelessWidget {
    const PreffinApp({super.key});

    @override
    Widget build(BuildContext: context) {
        return MaterialApp.router(
            title: "Preffin",
            debugShowCheckedModeBanner: false, //Hides the debug ribbon
            theme: AppTheme.light,
            routerConfig: appRouter,
        );
    }
}