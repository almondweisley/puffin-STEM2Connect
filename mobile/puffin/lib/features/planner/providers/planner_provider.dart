//The study plan for a course, and which of its items the student has done

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/dates.dart';
import '../../courses/providers/courses_provider.dart';
import '../data/planner_repository.dart';
import '../models/study_plan.dart';

class PlanNotifier extends Notifier<StudyPlan?> {
    PlanNotifier(this.courseId);

    final String courseId;

    @override
    StudyPlan? build() => ref.read(plannerRepositoryProvider).cached(courseId);

    //The server plans from the exam date saved on the unit, so a new date is saved there first
    Future<void> generate(DateTime examDate, {Set<String> weakTopicIds = const {}}) async {
        final saved = ref.read(courseProvider(courseId))?.examDate;
        if (saved == null || dateOnly(saved) != dateOnly(examDate)) {
            await ref.read(coursesProvider.notifier).setExamDate(courseId, examDate);
        }
        final plan = await ref.read(plannerRepositoryProvider).fetch(courseId, weakTopicIds: weakTopicIds);
        if (ref.mounted) state = plan;
    }
}

final planProvider = NotifierProvider.family<PlanNotifier, StudyPlan?, String>(PlanNotifier.new);

class PlanProgress extends Notifier<Set<String>> {
    PlanProgress(this.courseId);

    final String courseId;

    @override
    Set<String> build() => ref.read(plannerRepositoryProvider).doneItems(courseId);

    void setDone(String itemId, bool done) {
        state = done ? {...state, itemId} : ({...state}..remove(itemId));
        unawaited(ref.read(plannerRepositoryProvider).saveDoneItems(courseId, state));
    }
}

final planProgressProvider = NotifierProvider.family<PlanProgress, Set<String>, String>(PlanProgress.new);
