//Units, files and topics against the backend's endpoints

import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puffin/core/api/api_client.dart';
import 'package:puffin/core/api/endpoints.dart';
import 'package:puffin/core/storage/local_db.dart';
import 'package:puffin/features/courses/data/courses_repository.dart';
import 'package:puffin/features/courses/models/course.dart';
import 'package:puffin/features/courses/providers/courses_provider.dart';

import 'helpers.dart';

Map<String, dynamic> unit(int id, String name, {String? examDate}) =>
    {'id': id, 'name': name, 'code': 'MAT 12$id', 'exam_date': examDate};

Map<String, dynamic> document(int id, int course, String name, {String kind = 'notes', String status = 'ready', String error = ''}) => {
    'id': id,
    'course': course,
    'original_name': name,
    'kind': kind,
    'file_type': 'pdf',
    'page_count': 3,
    'ocr_used': false,
    'status': status,
    'error_message': error,
    'uploaded_at': '2026-11-10T09:00:00Z',
};

void main() {
    late LocalDb db;

    setUpAll(() async => db = await openTestDb());
    setUp(() => clearTestDb(db));

    test('loads each unit with its own files and topics, and saves them on the phone', () async {
        final api = FakeApi(onGet: (path) => switch (path) {
            Endpoints.courses => [unit(2, 'Statistics'), unit(1, 'Calculus I')],
            //Newest first, like the server
            Endpoints.documents => [
                document(6, 1, 'Week 2.pdf'),
                document(5, 1, 'Outline.pdf', kind: 'outline'),
                document(9, 2, 'Stats notes.pdf'),
            ],
            _ when path == Endpoints.courseTopics('1') => [{'id': 7, 'order': 1, 'title': 'Limits', 'description': ''}],
            _ => <Object>[],
        });

        final courses = await CoursesRepository(api, db).fetch();

        expect([for (final course in courses) course.title], ['Statistics', 'Calculus I']);
        expect(courses.first.files.single.name, 'Stats notes.pdf');
        expect([for (final file in courses.last.files) file.name], ['Outline.pdf', 'Week 2.pdf']);
        expect(courses.last.topics.single.title, 'Limits');
        expect(CoursesRepository(api, db).cached(), hasLength(2));
    });

    test('an upload sends the unit and kind, and reports a file the server could not read', () async {
        late FormData sent;
        final api = FakeApi(onPost: (path, data) {
            sent = data! as FormData;
            return document(5, 1, 'Scan.pdf', status: 'failed', error: "We couldn't find any readable text in this file.");
        });
        final file = UploadFile(name: 'Scan.pdf', kind: FileKind.notes, size: 3, bytes: Uint8List.fromList([1, 2, 3]));

        final uploaded = await CoursesRepository(api, db).upload('1', file);

        expect(api.posted, [Endpoints.documents]);
        expect(Map.fromEntries(sent.fields), {'course': '1', 'kind': 'notes'});
        expect(sent.files.single.value.filename, 'Scan.pdf');
        expect(uploaded.status, FileStatus.failed);
        expect(uploaded.error, "We couldn't find any readable text in this file.");
    });

    test('finding topics returns the new syllabus map in order', () async {
        final api = FakeApi(onPost: (path, data) => [
            {'id': 21, 'order': 1, 'title': 'Alkanes', 'description': ''},
            {'id': 22, 'order': 2, 'title': 'Alkenes', 'description': 'Addition reactions'},
        ]);

        final topics = await CoursesRepository(api, db).extractTopics('1');

        expect(api.posted, [Endpoints.extractTopics('1')]);
        expect([for (final topic in topics) topic.title], ['Alkanes', 'Alkenes']);
        expect(topics.last.summary, 'Addition reactions');
    });

    test('the exam date is saved on the server and on the phone', () async {
        Object? body;
        final api = FakeApi(onPatch: (path, data) {
            body = data;
            return unit(1, 'Calculus I', examDate: '2026-12-15');
        });
        const course = Course(id: '1', code: 'MAT 121', title: 'Calculus I', topics: [Topic(id: '7', title: 'Limits')]);

        final updated = await CoursesRepository(api, db).setExamDate(course, DateTime(2026, 12, 15));

        expect(api.patched, [Endpoints.course('1')]);
        expect(body, {'exam_date': '2026-12-15'});
        expect(updated.examDate, DateTime(2026, 12, 15));
        expect(updated.topics, hasLength(1));
        expect(CoursesRepository(api, db).cached().single.examDate, DateTime(2026, 12, 15));
    });

    test('removing a file deletes it on the server and takes it off the unit', () async {
        const course = Course(
            id: '1',
            code: 'MAT 121',
            title: 'Calculus I',
            files: [
                CourseFile(id: '5', name: 'Old notes.pdf', kind: FileKind.notes),
                CourseFile(id: '6', name: 'Week 2.pdf', kind: FileKind.notes),
            ],
        );
        await db.write(Boxes.courses, course.id, course.toJson());
        final api = FakeApi();
        final container = ProviderContainer(overrides: [apiClientProvider.overrideWithValue(api)]);
        addTearDown(container.dispose);
        await container.read(coursesProvider.future);

        await container.read(coursesProvider.notifier).removeFile(course, course.files.first);

        expect(api.deleted, [Endpoints.document('5')]);
        expect(container.read(courseProvider('1'))!.files.single.name, 'Week 2.pdf');
    });

    test('a path the server does not have yet gets a plain message', () {
        expect(
            describeError(refused('/courses/1/tutor/', 404, data: '<h1>Not Found</h1>')),
            "Puffin's server can't do this yet. It will work once the server is updated.",
        );
        expect(
            describeError(refused('/courses/9/', 404, data: {'detail': 'No Course matches the given query.'})),
            'No Course matches the given query.',
        );
    });
}
