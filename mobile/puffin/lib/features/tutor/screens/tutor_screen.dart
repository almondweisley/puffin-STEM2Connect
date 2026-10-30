import 'package:flutter/material.dart';

class TutorScreen extends StatelessWidget {
    const TutorScreen({super.key});

    @override
    Widget build (BuildContext: context) {
        return Scaffold(
            appBar: AppBar(
                title: const Text('Tutor')
            ),
            body: const Center(
                child: const Text('Ask questions about your notes here.')
            ),
        );
    }
}