//Gets the study plan from the server and keeps it, with the items ticked off, on the phone.
//The server works the plan out on every request and stores nothing, so the phone's copy is what works offline.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/storage/local_db.dart';
import '../models/study_plan.dart';

class PlannerRepository {
    PlannerRepository(this._api, this._db);

    final ApiClient _api;
    final LocalDb _db;

    StudyPlan? cached(String courseId) {
        final json = _db.read(Boxes.plans, courseId);
        return json == null ? null : StudyPlan.fromJson(json as Map<String, dynamic>);
    }

    //Planned from the exam date and topics saved on the unit, so set those first.
    //The server doesn't know the practice scores, so weak topics are moved up here.
    Future<StudyPlan> fetch(String courseId, {Set<String> weakTopicIds = const {}}) async {
        final data = await _api.get(Endpoints.plan(courseId));
        final plan = StudyPlan.fromJson(data as Map<String, dynamic>, courseId: courseId)
            .withWeakTopicsFirst(weakTopicIds);
        await _db.write(Boxes.plans, courseId, plan.toJson());
        return plan;
    }

    Set<String> doneItems(String courseId) => {
        for (final id in _db.read(Boxes.planProgress, courseId) as List? ?? const []) id as String,
    };

    Future<void> saveDoneItems(String courseId, Set<String> itemIds) =>
        _db.write(Boxes.planProgress, courseId, itemIds.toList());
}

final plannerRepositoryProvider = Provider<PlannerRepository>(
    (ref) => PlannerRepository(ref.watch(apiClientProvider), ref.watch(localDbProvider)),
);
