//Every screen and its path. Students who aren't signed in only see the sign in and sign up screens.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/auth_tokens.dart';
import '../widgets/app_shell.dart';
import '../../features/auth/screens/profile_screen.dart';
import '../../features/auth/screens/sign_in_screen.dart';
import '../../features/auth/screens/sign_up_screen.dart';
import '../../features/courses/screens/add_course_screen.dart';
import '../../features/courses/screens/course_detail_screen.dart';
import '../../features/courses/screens/courses_screen.dart';
import '../../features/planner/screens/planner_screen.dart';
import '../../features/practice/screens/flashcards_screen.dart';
import '../../features/practice/screens/practice_screen.dart';
import '../../features/practice/screens/quiz_screen.dart';
import '../../features/tutor/screens/tutor_screen.dart';

const _accountPaths = {'/sign-in', '/sign-up'};

final routerProvider = Provider<GoRouter>((ref) {
    final tokens = ref.watch(authTokensProvider);
    final router = GoRouter(
        initialLocation: '/courses',
        //Runs the redirect again whenever the student signs in or out, or their login runs out
        refreshListenable: tokens,
        redirect: (context, state) {
            final onAccountPage = _accountPaths.contains(state.matchedLocation);
            if (!tokens.signedIn) return onAccountPage ? null : '/sign-in';
            return onAccountPage ? '/courses' : null;
        },
        routes: [
            GoRoute(path: '/sign-in', builder: (context, state) => const SignInScreen()),
            GoRoute(path: '/sign-up', builder: (context, state) => const SignUpScreen()),
            //Opens over the tabs from the account button on My Courses, so back returns there
            GoRoute(path: '/profile', builder: (context, state) => const ProfileScreen()),
            StatefulShellRoute.indexedStack(
                builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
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
                                //e.g. /practice/quiz?course=12&topic=3. Questions are always for one topic.
                                GoRoute(
                                    path: 'quiz',
                                    builder: (context, state) => QuizScreen(
                                        courseId: state.uri.queryParameters['course']!,
                                        topicId: state.uri.queryParameters['topic']!,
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
    ref.onDispose(router.dispose);
    return router;
});
