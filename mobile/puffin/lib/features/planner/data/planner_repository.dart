//Builds the study plan on the server and keeps it, with the items ticked off, on the phone

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/endpoints.dart';
import '../../../core/storage/local_db.dart';
import '../../../core/utils/dates.dart';
import '../models/study_plan.dart';

class PlannerRepository {
    PlannerRepository(this._api, this._db);

    final ApiClient _api;
    final LocalDb _db;

    StudyPlan? cached(String courseId) {
        final json = _db.read(Boxes.plans, courseId);
        return json == null ? null : StudyPlan.fromJson(json as Map<String, dynamic>);
    }

    //Weak topics are sent along so the plan moves them up
    Future<StudyPlan> generate(
        String courseId, {
        required DateTime examDate,
        List<String> weakTopicIds = const [],
    }) async {
        final data = await _api.post(Endpoints.plan(courseId), data: {
            'exam_date': toApiDate(examDate),
            'weak_topic_ids': weakTopicIds,
        });
        final plan = StudyPlan.fromJson(data as Map<String, dynamic>);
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
