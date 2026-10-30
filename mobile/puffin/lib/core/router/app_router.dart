//Every screen and its path

import 'package:go_router/go_router.dart';

import '../widgets/app_shell.dart';
import '../../features/courses/screens/courses_screen.dart';
import '../../features/planner/screens/planner_screen.dart';
import '../../features/practice/screens/practice_screen.dart';
import '../../features/tutor/screens/tutor_screen.dart';    


final appRouter = GoRouter(
    initialLocation: '/courses',
    routes: [

    StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) => 
           AppShell(navigationShell: navigationShell), 
           //One branch per tab in the same order as the nav bar
        branches: [
            StatefulShellBranch(routes: [
                GoRoute(path: '/courses', builder: (context, state) => const CoursesScreen()),
            ]),
            StatefulShellBranch(routes: [
                GoRoute(path: '/plan', builder: (context, state) => const PlannerScreen()),
            ]),
            StatefulShellBranch(routes: [
                GoRoute(path: '/tutor', builder: (context, state) => const PracticeScreen()),
            ]),
            StatefulShellBranch(routes: [
                GoRoute(path: '/practice', builder: (context, state) => const TutorScreen()),
            ]),
        ],
        ),
    ],
);