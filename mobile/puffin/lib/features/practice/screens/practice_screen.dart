import 'package:flutter/material.dart';

class PracticeScreen extends StatelessWidget {
    const PracticeScreen({super.key});

    @override
    Widget build(BuildContext: context) {
        return Scaffold(
            appBar: AppBar(
                title: const Text('Practise')
            ),
            body: const Center(
                child: Text('Quizzes and weak topics will appear here.')
            ),
        );
    }
}