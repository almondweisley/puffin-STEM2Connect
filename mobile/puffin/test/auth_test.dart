//Signing up, in and out, and how the API client keeps the login fresh

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puffin/app.dart';
import 'package:puffin/core/api/api_client.dart';
import 'package:puffin/core/api/auth_tokens.dart';
import 'package:puffin/core/api/endpoints.dart';
import 'package:puffin/core/storage/local_db.dart';
import 'package:puffin/features/auth/providers/auth_provider.dart';

import 'helpers.dart';

const _signInMessage = 'Sign in to see your units, plans and practice.';

void main() {
    late LocalDb db;

    setUpAll(() async => db = await openTestDb());
    setUp(() => clearTestDb(db));

    group('The login token', () {
        late AuthTokens tokens;

        setUp(() async {
            tokens = AuthTokens(db);
            await tokens.save(access: 'old', refresh: 'refresh-1');
        });

        ApiClient client(FakeAdapter adapter) =>
            ApiClient(baseUrl: 'http://puffin.test/api', tokens: tokens, adapter: adapter);

        test('goes with every request except the account ones', () async {
            final adapter = FakeAdapter((request) => (200, {'access': 'a', 'refresh': 'r'}));
            final api = client(adapter);

            await api.get(Endpoints.courses);
            await api.post(Endpoints.login, data: {});

            expect(adapter.sent, ['GET /courses/ Bearer old', 'POST /auth/login/ -']);
        });

        test('is renewed once it expires, and the request is sent again', () async {
            final adapter = FakeAdapter((request) => switch (request.path) {
                Endpoints.refreshToken => (200, {'access': 'new'}),
                _ when request.headers['Authorization'] == 'Bearer new' => (200, [{'id': 1}]),
                _ => (401, {'detail': 'Given token not valid for any token type'}),
            });

            final data = await client(adapter).get(Endpoints.courses);

            expect(data, [{'id': 1}]);
            expect(tokens.access, 'new');
            expect(adapter.sent, ['GET /courses/ Bearer old', 'POST /auth/refresh/ -', 'GET /courses/ Bearer new']);
        });

        test('is renewed only once for requests that fail together', () async {
            var renewals = 0;
            final adapter = FakeAdapter((request) {
                if (request.path == Endpoints.refreshToken) {
                    renewals++;
                    return (200, {'access': 'new'});
                }
                return request.headers['Authorization'] == 'Bearer new' ? (200, <Object>[]) : (401, {});
            });
            final api = client(adapter);

            await Future.wait([api.get(Endpoints.courses), api.get(Endpoints.me)]);

            expect(renewals, 1);
        });

        test('signs the student out when the login has run out', () async {
            final adapter = FakeAdapter((request) => (401, {'detail': 'Token is invalid or expired'}));

            await expectLater(
                client(adapter).get(Endpoints.courses),
                throwsA(isA<DioException>().having((error) => error.response?.statusCode, 'status', 401)),
            );
            expect(tokens.signedIn, isFalse);
        });
    });

    group('Signing in', () {
        FakeApi server() => FakeApi(
            onPost: (path, data) => {'access': 'a', 'refresh': 'r'},
            onGet: (path) => {'id': 1, 'email': 'b@uni.ac.ke', 'university': 'Strathmore University'},
        );

        ProviderContainer container(FakeApi api) {
            final container = ProviderContainer(overrides: [apiClientProvider.overrideWithValue(api)]);
            addTearDown(container.dispose);
            return container;
        }

        test('as a different student clears what the last one saved', () async {
            await signInForTests(db, email: 'a@uni.ac.ke');
            await db.write(Boxes.courses, '1', {'id': 1, 'title': 'Calculus I'});

            await container(server()).read(authProvider.notifier).signIn(email: ' B@uni.ac.ke ', password: 'secret123');

            expect(db.box(Boxes.courses).isEmpty, isTrue);
            expect(AuthTokens(db).signedIn, isTrue);
        });

        test('as the same student keeps their saved units', () async {
            await signInForTests(db, email: 'b@uni.ac.ke');
            await db.write(Boxes.courses, '1', {'id': 1, 'title': 'Calculus I'});

            await container(server()).read(authProvider.notifier).signIn(email: 'b@uni.ac.ke', password: 'secret123');

            expect(db.box(Boxes.courses).length, 1);
        });

        test('fills in the university from the server', () async {
            final app = container(server());

            await app.read(authProvider.notifier).signIn(email: 'b@uni.ac.ke', password: 'secret123');
            await pumpEventQueue();

            expect(app.read(authProvider)?.university, 'Strathmore University');
        });
    });

    group('Account screens', () {
        Future<void> openApp(WidgetTester tester, FakeApi api) async {
            await tester.pumpWidget(ProviderScope(
                overrides: [apiClientProvider.overrideWithValue(api)],
                retry: (retryCount, error) => null,//Fail straight away instead of retrying
                child: const PuffinApp(),
            ));
            await tester.pumpAndSettle();
        }

        //Lists only build what is on screen, so scroll down to anything near the bottom first.
        //The scroll only takes effect on the next frame, hence the pump.
        Future<void> scrollTo(WidgetTester tester, Finder finder) async {
            await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
            await tester.pumpAndSettle();
        }

        Future<void> tapButton(WidgetTester tester, String label) async {
            final button = find.widgetWithText(FilledButton, label);
            await scrollTo(tester, button);
            await tester.tap(button);
            await tester.pumpAndSettle();
        }

        Future<void> fillSignUp(WidgetTester tester) async {
            await tester.tap(find.text('New to Puffin? Create an account'));
            await tester.pumpAndSettle();
            await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'b@uni.ac.ke');
            await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'secret123');
            await tester.enterText(find.widgetWithText(TextFormField, 'University'), 'Strathmore University');
        }

        testWidgets('the app opens on sign in when nobody is signed in', (tester) async {
            await openApp(tester, FakeApi());

            expect(find.text(_signInMessage), findsOneWidget);
            expect(find.text('My Courses'), findsNothing);
        });

        testWidgets('signing in opens My Courses', (tester) async {
            final api = FakeApi(
                onPost: (path, data) => {'access': 'a', 'refresh': 'r'},
                onGet: (path) => path == Endpoints.me ? {'email': 'b@uni.ac.ke', 'university': 'Strathmore'} : [],
            );
            await openApp(tester, api);

            await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'b@uni.ac.ke');
            await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'secret123');
            await tapButton(tester, 'Sign in');

            expect(api.posted, [Endpoints.login]);
            expect(find.text('Add your first unit'), findsOneWidget);
        });

        testWidgets('a wrong password gets a clear message', (tester) async {
            await openApp(tester, FakeApi(onPost: (path, data) => throw refused(path, 401)));

            await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'b@uni.ac.ke');
            await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'wrong-password');
            await tapButton(tester, 'Sign in');

            expect(find.text("That email and password don't match an account."), findsOneWidget);
        });

        testWidgets('creating an account needs the AI notice ticked', (tester) async {
            final api = FakeApi(onPost: (path, data) => {});
            await openApp(tester, api);

            await fillSignUp(tester);
            await tapButton(tester, 'Create account');

            expect(find.text('Tick this to create your account'), findsOneWidget);
            expect(api.posted, isEmpty);
        });

        testWidgets("the server's checks show under the field they are about", (tester) async {
            final api = FakeApi(
                onPost: (path, data) =>
                    throw refused(path, 400, data: {'email': ['An account with this email already exists.']}),
            );
            await openApp(tester, api);

            await fillSignUp(tester);
            await scrollTo(tester, find.text('I understand and agree'));
            await tester.tap(find.text('I understand and agree'));
            await tapButton(tester, 'Create account');

            expect(api.posted, [Endpoints.register]);
            expect(find.text('An account with this email already exists.'), findsOneWidget);
            expect(find.text('Some details need fixing. See the messages above.'), findsOneWidget);
        });

        testWidgets('signing out clears the phone and goes back to sign in', (tester) async {
            await tester.runAsync(() async {
                await signInForTests(db);
                await db.write(Boxes.courses, '1', {'id': 1, 'code': 'MAT 121', 'title': 'Calculus I'});
            });
            await openApp(tester, FakeApi());

            await tester.tap(find.byTooltip('Account'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Sign out'));
            await tester.pumpAndSettle();
            await tapButton(tester, 'Sign out');

            expect(find.text(_signInMessage), findsOneWidget);
            expect(db.box(Boxes.courses).isEmpty, isTrue);
        });

        testWidgets('the profile shows who is signed in and saves a new university', (tester) async {
            await tester.runAsync(() => signInForTests(db));
            final api = FakeApi(
                onGet: (path) => path == Endpoints.me
                    ? {'email': 'student@uni.ac.ke', 'university': 'Strathmore University'}
                    : <Object>[],
                onPatch: (path, data) => {'email': 'student@uni.ac.ke', 'university': (data! as Map)['university']},
            );
            await openApp(tester, api);

            await tester.tap(find.byTooltip('Account'));
            await tester.pumpAndSettle();

            expect(find.text('student@uni.ac.ke'), findsOneWidget);
            expect(find.text('Strathmore University'), findsOneWidget);

            await tester.enterText(find.widgetWithText(TextFormField, 'University'), 'University of Nairobi');
            await tapButton(tester, 'Save');

            expect(api.patched, [Endpoints.me]);
            expect(find.text('University saved.'), findsOneWidget);
        });

        testWidgets('saving the profile offline says so and keeps what was typed', (tester) async {
            await tester.runAsync(() => signInForTests(db));
            await openApp(tester, FakeApi());

            await tester.tap(find.byTooltip('Account'));
            await tester.pumpAndSettle();
            await tester.enterText(find.widgetWithText(TextFormField, 'University'), 'University of Nairobi');
            await tapButton(tester, 'Save');

            expect(find.text("Can't reach Puffin. Check your data or Wi-Fi and try again."), findsOneWidget);
            expect(find.text('University of Nairobi'), findsOneWidget);
        });
    });
}
