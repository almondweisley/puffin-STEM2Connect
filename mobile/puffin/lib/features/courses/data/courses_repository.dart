//Loads and saves course packs. The phone's copy is shown first, so the app still opens offline.

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/storage/local_db.dart';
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

    final ApiClient _api;
    final LocalDb _db;

    List<Course> cached() => [
        for (final json in _db.readAll(Boxes.courses)) Course.fromJson(json as Map<String, dynamic>),
    ];

    //Replaces the phone's copy with the server's list
    Future<List<Course>> fetch() async {
        final data = await _api.get(Endpoints.courses) as List;
        final courses = [for (final json in data) Course.fromJson(json as Map<String, dynamic>)];
        await _db.box(Boxes.courses).clear();
        for (final course in courses) {
            await save(course);
        }
        return courses;
    }

    Future<Course> create({required String code, required String title}) async {
        final data = await _api.post(Endpoints.courses, data: {'code': code, 'title': title});
        final course = Course.fromJson(data as Map<String, dynamic>);
        await save(course);
        return course;
    }

    Future<CourseFile> upload(
        String courseId,
        UploadFile file, {
        void Function(double progress)? onProgress,
    }) async {
        final form = FormData.fromMap({'kind': file.kind.apiName, 'file': await file.toMultipart()});
        final data = await _api.post(
            Endpoints.courseFiles(courseId),
            data: form,
            onSendProgress: (sent, total) {
                if (total > 0) onProgress?.call(sent / total);
            },
        );
        return CourseFile.fromJson(data as Map<String, dynamic>);
    }

    //Asks the server to read the outline and pull out the topics
    Future<Course> extractTopics(String courseId) async {
        final data = await _api.post(Endpoints.extractTopics(courseId));
        final course = Course.fromJson(data as Map<String, dynamic>);
        await save(course);
        return course;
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
