//The study plan from GET /api/courses/{id}/plan/, and weak topics moved up on the phone

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puffin/app.dart';
import 'package:puffin/core/api/api_client.dart';
import 'package:puffin/core/api/endpoints.dart';
import 'package:puffin/core/storage/local_db.dart';
import 'package:puffin/core/utils/dates.dart';
import 'package:puffin/features/courses/models/course.dart';
import 'package:puffin/features/courses/providers/courses_provider.dart';
import 'package:puffin/features/planner/data/planner_repository.dart';
import 'package:puffin/features/planner/models/study_plan.dart';
import 'package:puffin/features/planner/providers/planner_provider.dart';

import 'helpers.dart';

final today = dateOnly(DateTime.now());
String day(int offset) => toApiDate(today.add(Duration(days: offset)));

//Three weeks from today, like the server builds them: two study weeks, then revision
Map<String, dynamic> serverPlan({String? warning}) => {
    'exam_date': day(20),
    'days_left': 20,
    'weeks_left': 3,
    'warning': warning,
    'weeks': [
        {'week': 1, 'start_date': day(0), 'end_date': day(6), 'kind': 'study', 'topics': [{'id': 1, 'title': 'Limits'}]},
        {
            'week': 2,
            'start_date': day(7),
            'end_date': day(13),
            'kind': 'study',
            'topics': [
                {'id': 2, 'title': 'Derivatives'},
                {'id': 3, 'title': 'Integrals'},
            ],
        },
        {'week': 3, 'start_date': day(14), 'end_date': day(20), 'kind': 'revision', 'topics': []},
    ],
};

Course calculus({DateTime? examDate}) => Course(
    id: '1',
    code: 'MAT 121',
    title: 'Calculus I',
    examDate: examDate,
    topics: const [
        Topic(id: '1', title: 'Limits'),
        Topic(id: '2', title: 'Derivatives'),
        Topic(id: '3', title: 'Integrals'),
    ],
);

List<List<String>> titlesByWeek(StudyPlan plan) => [
    for (final week in plan.weeks) [for (final item in week.items) item.title],
];

void main() {
    late LocalDb db;

    setUpAll(() async => db = await openTestDb());
    setUp(() => clearTestDb(db));

    group('Weak topics', () {
        final plan = StudyPlan.fromJson(serverPlan(), courseId: '1');

        test('move from a later week into this week, unticked', () {
            final moved = plan.withWeakTopicsFirst({'3'}, today: today);

            expect(titlesByWeek(moved), [
                ['Integrals', 'Limits'],
                ['Derivatives'],
                <String>[],
            ]);
            expect(moved.weeks.first.items.first.weak, isTrue);
            expect(moved.weeks.first.items.first.id, 'weak-3');
        });

        test('from a week that has passed come back this week', () {
            final moved = plan.withWeakTopicsFirst({'1'}, today: today.add(const Duration(days: 8)));

            expect(titlesByWeek(moved), [
                <String>[],
                ['Limits', 'Derivatives', 'Integrals'],
                <String>[],
            ]);
        });

        test('already in this week stay put and are marked', () {
            final moved = plan.withWeakTopicsFirst({'1'}, today: today);

            expect(titlesByWeek(moved), titlesByWeek(plan));
            expect(moved.weakTopicIds, {'1'});
        });
    });

    group('Building the plan', () {
        Future<(ProviderContainer, List<String>)> open({DateTime? savedExamDate}) async {
            await db.write(Boxes.courses, '1', calculus(examDate: savedExamDate).toJson());
            final calls = <String>[];
            final api = FakeApi(
                onPatch: (path, data) {
                    calls.add('PATCH $path $data');
                    return {'id': 1, 'name': 'Calculus I', 'code': 'MAT 121', 'exam_date': (data as Map)['exam_date']};
                },
                onGet: (path) {
                    //Anything else, like the course list refreshing in the background, is offline
                    if (path != Endpoints.plan('1')) throw offline(path);
                    calls.add('GET $path');
                    return serverPlan();
                },
            );
            final container = ProviderContainer(overrides: [apiClientProvider.overrideWithValue(api)]);
            addTearDown(container.dispose);
            await container.read(coursesProvider.future);
            return (container, calls);
        }

        test('saves a new exam date on the unit first, then gets the plan', () async {
            final (container, calls) = await open();
            final examDate = DateTime.parse(day(20));

            await container.read(planProvider('1').notifier).generate(examDate, weakTopicIds: {'3'});

            expect(calls, ['PATCH /courses/1/ {exam_date: ${day(20)}}', 'GET /courses/1/plan/']);
            expect(container.read(courseProvider('1'))!.examDate, examDate);
            expect(container.read(planProvider('1'))!.weakTopicIds, {'3'});
            expect(PlannerRepository(FakeApi(), db).cached('1')!.weakTopicIds, {'3'});
        });

        test('skips saving the exam date when the unit already has it', () async {
            final examDate = DateTime.parse(day(20));
            final (container, calls) = await open(savedExamDate: examDate);

            await container.read(planProvider('1').notifier).generate(examDate);

            expect(calls, ['GET /courses/1/plan/']);
        });
    });

    testWidgets("the plan shows the server's warning and what to do in revision week", (tester) async {
        const warning = 'This plan has up to 12 topics a week, which is a lot.';
        final plan = StudyPlan.fromJson(serverPlan(warning: warning), courseId: '1');
        await tester.runAsync(() async {
            await signInForTests(db);
            await db.write(Boxes.courses, '1', calculus(examDate: plan.examDate).toJson());
            await db.write(Boxes.plans, '1', plan.toJson());
        });
        await tester.pumpWidget(ProviderScope(
            overrides: [apiClientProvider.overrideWithValue(FakeApi())],
            retry: (retryCount, error) => null,//Fail straight away instead of retrying
            child: const PuffinApp(),
        ));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Plan'));
        await tester.pumpAndSettle();

        expect(find.text(warning), findsOneWidget);
        expect(find.text('Your topics or exam date changed since this plan was made.'), findsNothing);
        await tester.scrollUntilVisible(find.text(WeekKind.revision.advice), 200, scrollable: find.byType(Scrollable).first);
        expect(find.text('Revision'), findsOneWidget);
    });
}
