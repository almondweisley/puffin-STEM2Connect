//Practising: a quick quiz on one topic, marking on the server, and the marks and guide it sends back

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puffin/app.dart';
import 'package:puffin/core/api/api_client.dart';
import 'package:puffin/core/api/endpoints.dart';
import 'package:puffin/core/storage/local_db.dart';
import 'package:puffin/features/courses/models/course.dart';

import 'helpers.dart';

const calculus = Course(
    id: '1',
    code: 'MAT 121',
    title: 'Calculus I',
    topics: [Topic(id: '7', title: 'Limits'), Topic(id: '8', title: 'Derivatives')],
);

void main() {
    late LocalDb db;

    setUpAll(() async => db = await openTestDb());
    setUp(() => clearTestDb(db));

    Future<void> openPractice(WidgetTester tester, FakeApi api) async {
        await tester.runAsync(() async {
            await signInForTests(db);
            await db.write(Boxes.courses, calculus.id, calculus.toJson());
        });
        await tester.pumpWidget(ProviderScope(
            overrides: [apiClientProvider.overrideWithValue(api)],
            retry: (retryCount, error) => null,//Fail straight away instead of retrying
            child: const PuffinApp(),
        ));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Practice'));
        await tester.pumpAndSettle();
    }

    testWidgets("a quick quiz asks for one topic's questions and shows the server's marks and guide", (tester) async {
        final sent = <String, Object?>{};
        final api = FakeApi(onPost: (path, data) {
            sent[path] = data;
            return path == Endpoints.practiceQuestions('1')
                ? {
                    'questions': [
                        {'id': 11, 'topic': 7, 'text': 'Find the limit as x tends to 2.', 'max_marks': 2, 'created_at': '2026-11-21T08:00:00Z'},
                    ],
                }
                : {
                    'id': 5,
                    'question': 11,
                    'marks_awarded': 1,
                    'max_marks': 2,
                    'feedback': 'You factored but did not cancel.',
                    'marking_guide': 'Factor, cancel, then substitute.',
                    'created_at': '2026-11-21T08:05:00Z',
                };
        });
        await openPractice(tester, api);

        //Nothing practised yet, so the quick quiz takes the first topic
        await tester.tap(find.text('Start quiz'));
        await tester.pumpAndSettle();

        expect(sent[Endpoints.practiceQuestions('1')], {'topic': 7, 'count': 5});
        expect(find.text('Quiz · Limits'), findsOneWidget);
        expect(find.text('2 marks'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Factor it');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Check answer'));
        await tester.pumpAndSettle();

        expect(sent[Endpoints.answerQuestion('11')], {'answer': 'Factor it'});
        expect(find.text('Partly right · 1 of 2 marks'), findsOneWidget);
        expect(find.text('Marking guide: Factor, cancel, then substitute.'), findsOneWidget);
    });

    testWidgets("the server's reason shows when a topic has no notes", (tester) async {
        final api = FakeApi(
            onPost: (path, data) => throw refused(
                path,
                400,
                data: {'detail': "Your notes don't cover this topic yet. Upload notes about it first."},
            ),
        );
        await openPractice(tester, api);

        await tester.tap(find.text('Start quiz'));
        await tester.pumpAndSettle();

        expect(find.text("Your notes don't cover this topic yet. Upload notes about it first."), findsOneWidget);
    });
}
