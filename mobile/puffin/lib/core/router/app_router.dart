//Every screen and its path

import 'package:go_router/go_router.dart';

import '../widgets/app_shell.dart';
import '../../features/courses/screens/add_course_screen.dart';
import '../../features/courses/screens/course_detail_screen.dart';
import '../../features/courses/screens/courses_screen.dart';
import '../../features/planner/screens/planner_screen.dart';
import '../../features/practice/screens/flashcards_screen.dart';
import '../../features/practice/screens/practice_screen.dart';
import '../../features/practice/screens/quiz_screen.dart';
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
                GoRoute(
                    path: '/courses',
                    builder: (context, state) => const CoursesScreen(),
                    routes: [
                        //'new' comes before ':id' so it isn't read as a course id
                        GoRoute(path: 'new', builder: (context, state) => const AddCourseScreen()),
                        GoRoute(
                            path: ':id',
                            builder: (context, state) => CourseDetailScreen(courseId: state.pathParameters['id']!),
                        ),
                    ],
                ),
            ]),
            StatefulShellBranch(routes: [
                GoRoute(path: '/plan', builder: (context, state) => const PlannerScreen()),
            ]),
            StatefulShellBranch(routes: [
                GoRoute(path: '/tutor', builder: (context, state) => const TutorScreen()),
            ]),
            StatefulShellBranch(routes: [
                GoRoute(
                    path: '/practice',
                    builder: (context, state) => const PracticeScreen(),
                    routes: [
                        //e.g. /practice/quiz?course=12&topic=3, leave out topic for all topics
                        GoRoute(
                            path: 'quiz',
                            builder: (context, state) => QuizScreen(
                                courseId: state.uri.queryParameters['course']!,
                                topicId: state.uri.queryParameters['topic'],
                            ),
                        ),
                        GoRoute(
                            path: 'flashcards',
                            builder: (context, state) =>
                                FlashcardsScreen(courseId: state.uri.queryParameters['course']!),
                        ),
                    ],
                ),
            ]),
        ],
        ),
    ],
);
