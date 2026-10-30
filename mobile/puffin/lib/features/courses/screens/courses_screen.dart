import 'package:flutter/material.dart';

class CoursesScreen extends StatelessWidget {
    const CoursesScreen({super.key});

    @override
    Widget build(BuilContext: context) {
        return Scaffold(
            appBar: AppBar(
                title: const Text('My Courses')),
                body: const Center(
                    child: Text('Upload your course outline and notes here.')
                ),
            );
    }
}