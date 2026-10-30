//For colours and styles

import 'package:flutter/material.dart';

class AppTheme{
    AppTheme._(),//private constructor, this class holds only static values

    static const Color _seed = Color(0xFF1B7F5B);

    static ThemeData get light => ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _seed),
        appBarTheme: const AppBarTheme(centerTitile: true),
    );
}