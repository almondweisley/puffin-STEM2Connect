//Loads and saves course packs. The phone's copy is shown first, so the app still opens offline.

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/storage/local_db.dart';
import '../../../core/utils/dates.dart';
import '../models/course.dart';

//A file the student picked but hasn't uploaded yet. The web gives bytes, phones give a path.
class UploadFile {
    const UploadFile({required this.name, required this.kind, required this.size, this.path, this.bytes});

    final String name;
    final FileKind kind;
    final int size;
    final String? path;
    final Uint8List? bytes;

    Future<MultipartFile> toMultipart() async => bytes != null
        ? MultipartFile.fromBytes(bytes!, filename: name)
        : MultipartFile.fromFile(path!, filename: name);
}

class CoursesRepository {
    CoursesRepository(this._api, this._db);

    //The server reads a file, or the outline's topics, before it replies.
    //Scanned pages go through the AI one at a time, so this can take minutes.
    static const processingTimeout = Duration(minutes: 10);

    final ApiClient _api;
    final LocalDb _db;

    List<Course> cached() => [
        for (final json in _db.readAll(Boxes.courses)) Course.fromJson(json as Map<String, dynamic>),
    ];

    //Replaces the phone's copy with the server's. Units, files and topics each come from their own endpoint.
    Future<List<Course>> fetch() async {
        final courseData = await _api.get(Endpoints.courses) as List;
        final fileData = await _api.get(Endpoints.documents) as List;

        //The server lists files newest first; the app shows them in the order they were added
        final filesByCourse = <String, List<CourseFile>>{};
        for (final json in fileData.reversed) {
            final file = json as Map<String, dynamic>;
            filesByCourse.putIfAbsent('${file['course']}', () => []).add(CourseFile.fromJson(file));
        }

        final units = [for (final json in courseData) Course.fromJson(json as Map<String, dynamic>)];
        final topicLists = await Future.wait([for (final unit in units) topics(unit.id)]);
        final courses = [
            for (final (index, unit) in units.indexed)
                unit.copyWith(files: filesByCourse[unit.id] ?? const [], topics: topicLists[index]),
        ];

        await _db.box(Boxes.courses).clear();
        for (final course in courses) {
            await save(course);
        }
        return courses;
    }

    //The syllabus map, in the order of the course outline
    Future<List<Topic>> topics(String courseId) async => [
        for (final json in await _api.get(Endpoints.courseTopics(courseId)) as List)
            Topic.fromJson(json as Map<String, dynamic>),
    ];

    Future<Course> create({required String code, required String title}) async {
        final data = await _api.post(Endpoints.courses, data: {'code': code, 'name': title});
        final course = Course.fromJson(data as Map<String, dynamic>);
        await save(course);
        return course;
    }

    //The reply already says whether the server could read the file. A file it couldn't read still comes back,
    //with status failed and the reason.
    Future<CourseFile> upload(
        String courseId,
        UploadFile file, {
        void Function(double progress)? onProgress,
    }) async {
        final form = FormData.fromMap({
            'course': courseId,
            'kind': file.kind.apiName,
            'file': await file.toMultipart(),
        });
        final data = await _api.post(
            Endpoints.documents,
            data: form,
            timeout: processingTimeout,
            onSendProgress: (sent, total) {
                if (total > 0) onProgress?.call(sent / total);
            },
        );
        return CourseFile.fromJson(data as Map<String, dynamic>);
    }

    Future<void> deleteFile(String fileId) => _api.delete(Endpoints.document(fileId));

    //Asks the server to read the outline and pull out the topics. This replaces the old ones.
    Future<List<Topic>> extractTopics(String courseId) async {
        final data = await _api.post(Endpoints.extractTopics(courseId), timeout: processingTimeout) as List;
        return [for (final json in data) Topic.fromJson(json as Map<String, dynamic>)];
    }

    //The study plan is built from the exam date saved on the unit
    Future<Course> setExamDate(Course course, DateTime examDate) async {
        final data = await _api.patch(Endpoints.course(course.id), data: {'exam_date': toApiDate(examDate)});
        final updated = course.copyWith(examDate: Course.fromJson(data as Map<String, dynamic>).examDate);
        await save(updated);
        return updated;
    }

    Future<void> save(Course course) => _db.write(Boxes.courses, course.id, course.toJson());

    //Deletes the course on the server, then everything saved for it on the phone
    Future<void> delete(String courseId) async {
        await _api.delete(Endpoints.course(courseId));
        for (final name in [Boxes.courses, Boxes.plans, Boxes.planProgress, Boxes.chats, Boxes.questions, Boxes.flashcards]) {
            await _db.delete(name, courseId);
        }
        final answers = _db.box(Boxes.answers);
        final keys = [
            for (final key in answers.keys)
                if ((jsonDecode(answers.get(key)!) as Map)['course_id'] == courseId) key,
        ];
        await answers.deleteAll(keys);
    }
}

final coursesRepositoryProvider = Provider<CoursesRepository>(
    (ref) => CoursesRepository(ref.watch(apiClientProvider), ref.watch(localDbProvider)),
);
