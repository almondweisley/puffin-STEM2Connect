//The student's courses, and which one the Plan, Tutor and Practice tabs are working on

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/local_db.dart';
import '../data/courses_repository.dart';
import '../models/course.dart';

class CoursesNotifier extends AsyncNotifier<List<Course>> {
    CoursesRepository get _repo => ref.read(coursesRepositoryProvider);

    @override
    Future<List<Course>> build() async {
        final cached = _repo.cached();
        if (cached.isEmpty) return _repo.fetch();
        //Show the phone's copy straight away and refresh from the server in the background
        unawaited(refresh());
        return cached;
    }

    Future<void> refresh() async {
        try {
            final courses = await _repo.fetch();
            if (ref.mounted) state = AsyncData(courses);
        } catch (_) {
            //Offline, so keep showing the saved copy
        }
    }

    Future<Course> create({required String code, required String title}) async {
        final course = await _repo.create(code: code, title: title);
        _put(course);
        return course;
    }

    //The new file is the last one in the returned course's files
    Future<Course> upload(Course course, UploadFile file, {void Function(double progress)? onProgress}) async {
        final uploaded = await _repo.upload(course.id, file, onProgress: onProgress);
        final current = byId(course.id) ?? course;
        final updated = current.copyWith(files: [...current.files, uploaded]);
        await _repo.save(updated);
        _put(updated);
        return updated;
    }

    Future<Course> removeFile(Course course, CourseFile file) async {
        await _repo.deleteFile(file.id);
        final current = byId(course.id) ?? course;
        final updated = current.copyWith(files: [
            for (final existing in current.files)
                if (existing.id != file.id) existing,
        ]);
        await _repo.save(updated);
        _put(updated);
        return updated;
    }

    Future<Course> findTopics(Course course) async {
        final topics = await _repo.extractTopics(course.id);
        final updated = (byId(course.id) ?? course).copyWith(topics: topics);
        await _repo.save(updated);
        _put(updated);
        return updated;
    }

    //Saves the exam date on the server, which builds the study plan from it
    Future<Course?> setExamDate(String courseId, DateTime examDate) async {
        final course = byId(courseId);
        if (course == null) return null;
        final updated = await _repo.setExamDate(course, examDate);
        _put(updated);
        return updated;
    }

    Future<void> remove(String courseId) async {
        await _repo.delete(courseId);
        state = AsyncData([
            for (final course in state.value ?? const <Course>[])
                if (course.id != courseId) course,
        ]);
    }

    Course? byId(String courseId) => state.value?.where((course) => course.id == courseId).firstOrNull;

    //New units go first, the same order the server lists them in
    void _put(Course course) {
        final courses = [...?state.value];
        final index = courses.indexWhere((existing) => existing.id == course.id);
        if (index == -1) {
            courses.insert(0, course);
        } else {
            courses[index] = course;
        }
        state = AsyncData(courses);
    }
}

final coursesProvider = AsyncNotifierProvider<CoursesNotifier, List<Course>>(CoursesNotifier.new);

final courseProvider = Provider.family<Course?, String>(
    (ref, courseId) => ref.watch(coursesProvider).value?.where((course) => course.id == courseId).firstOrNull,
);

//Remembered between launches
class ActiveCourseId extends Notifier<String?> {
    @override
    String? build() => ref.read(localDbProvider).read(Boxes.settings, 'active_course') as String?;

    void select(String courseId) {
        state = courseId;
        unawaited(ref.read(localDbProvider).write(Boxes.settings, 'active_course', courseId));
    }
}

final activeCourseIdProvider = NotifierProvider<ActiveCourseId, String?>(ActiveCourseId.new);

//The course the Plan, Tutor and Practice tabs show. Falls back to the first course.
final activeCourseProvider = Provider<Course?>((ref) {
    final courses = ref.watch(coursesProvider).value ?? const <Course>[];
    if (courses.isEmpty) return null;
    final activeId = ref.watch(activeCourseIdProvider);
    return courses.where((course) => course.id == activeId).firstOrNull ?? courses.first;
});
