//Asking the tutor: what is sent to the ask endpoint, and hint-first's "Show full answer"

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
    topics: [Topic(id: 't1', title: 'Limits')],
);

void main() {
    late LocalDb db;

    setUpAll(() async => db = await openTestDb());
    setUp(() => clearTestDb(db));

    Future<void> openTutor(WidgetTester tester, FakeApi api) async {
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
        await tester.tap(find.text('Tutor'));
        await tester.pumpAndSettle();
    }

    testWidgets('hint-first gets a hint, then the full answer when asked', (tester) async {
        final sent = <Object?>[];
        final api = FakeApi(onPost: (path, data) {
            sent.add(data);
            return (data! as Map)['mode'] == 'hint'
                ? {
                    'mode': 'hint',
                    'source': 'notes',
                    'notice': null,
                    'answer': 'Try factoring the top.',
                    'sources': [
                        {'document_id': 3, 'document': 'Notes.pdf', 'page': 9, 'from_ocr': false},
                    ],
                }
                : {'mode': 'full', 'source': 'notes', 'notice': null, 'answer': 'The limit is 4.', 'sources': []};
        });
        await openTutor(tester, api);

        await tester.tap(find.text('Explain Limits'));
        await tester.pumpAndSettle();

        expect(find.text('Try factoring the top.'), findsOneWidget);
        expect(find.text('Notes.pdf · p. 9'), findsOneWidget);
        expect(find.text('The limit is 4.'), findsNothing);

        await tester.tap(find.text('Show full answer'));
        await tester.pumpAndSettle();

        expect(api.posted, [Endpoints.tutor('1'), Endpoints.tutor('1')]);
        expect(sent, [
            {'question': 'Explain Limits', 'mode': 'hint'},
            {'question': 'Explain Limits', 'mode': 'full'},
        ]);
        expect(find.text('The limit is 4.'), findsOneWidget);
        expect(find.text('Show full answer'), findsNothing);
    });

    testWidgets("the server's reason shows when the tutor can't answer", (tester) async {
        final api = FakeApi(
            onPost: (path, data) => throw refused(path, 400, data: {'detail': 'This course has no notes yet. Upload your notes first.'}),
        );
        await openTutor(tester, api);

        await tester.tap(find.text('Explain Limits'));
        await tester.pumpAndSettle();

        expect(find.text('This course has no notes yet. Upload your notes first.'), findsOneWidget);
    });
}
