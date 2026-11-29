//Once signed in, the app opens on My Courses and copes with no units, no connection, and units saved offline

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puffin/app.dart';
import 'package:puffin/core/api/api_client.dart';
import 'package:puffin/core/storage/local_db.dart';
import 'package:puffin/features/courses/models/course.dart';

import 'helpers.dart';

const calculus = Course(
    id: '1',
    code: 'MAT 121',
    title: 'Calculus I',
    topics: [Topic(id: 't1', title: 'Limits'), Topic(id: 't2', title: 'Derivatives')],
);

void main() {
    late LocalDb db;

    setUpAll(() async => db = await openTestDb());
    setUp(() async {
        await clearTestDb(db);
        await signInForTests(db);
    });

    Future<void> openApp(WidgetTester tester, FakeApi api) async {
        await tester.pumpWidget(ProviderScope(
            overrides: [apiClientProvider.overrideWithValue(api)],
            retry: (retryCount, error) => null,//Fail straight away instead of retrying
            child: const PuffinApp(),
        ));
        await tester.pumpAndSettle();
    }

    testWidgets('asks for a first unit when there are none', (tester) async {
        await openApp(tester, FakeApi(onGet: (path) => []));

        expect(find.text('My Courses'), findsOneWidget);
        expect(find.text('Add your first unit'), findsOneWidget);
    });

    testWidgets('explains when the server cannot be reached and nothing is saved', (tester) async {
        await openApp(tester, FakeApi());

        expect(find.text("Can't load your units"), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('shows units saved on the phone while offline, and the tutor works on them', (tester) async {
        await tester.runAsync(() => db.write(Boxes.courses, calculus.id, calculus.toJson()));

        await openApp(tester, FakeApi());

        expect(find.text('MAT 121 · Calculus I'), findsOneWidget);
        expect(find.text('2 topics · 0 files'), findsOneWidget);

        await tester.tap(find.text('Tutor'));
        await tester.pumpAndSettle();

        expect(find.text('Ask about MAT 121'), findsOneWidget);
        expect(find.text('Explain Limits'), findsOneWidget);
        expect(find.byTooltip('Hint-first is on'), findsOneWidget);
    });
}
