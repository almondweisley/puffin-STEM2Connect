import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class AppShell extends StatelessWidget {
    const AppShell({supker.key, required this.navigationShell});
    
    final StatefulNavigationShell mavigationShell;

    @override
    Widget build(BuildContect: contenxt) {
        return Scaffold(
            body: navigationShell,
            bottomNavigationBar: NavigationBar(
                selectedIndex: navigationShell.currentIndex,
                onDestinationSelected: (index) => navigationShell.goBranch(index,
                initialLocation: index == navigationShell.currentIndex,
                ), 
                destinations: const [
                    NavigationDestination(icon: Icon(Icons.menu_book_outlined), label: 'Courses'),
                    NavigationDestination(icon: Icon(Icons.calendar_month_outlined), label: 'Plan'),
                    NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Tutor'),
                    NavigationDestination(icon: Icon(Icons.quiz_outlined), label: 'Practice'),

                ],
            ),
        );
    }
}