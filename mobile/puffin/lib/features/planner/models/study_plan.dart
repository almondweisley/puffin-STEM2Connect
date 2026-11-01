//The week-by-week plan built from the syllabus topics and the exam date

import '../../../core/utils/dates.dart';

class StudyPlan {
    const StudyPlan({required this.courseId, required this.examDate, required this.weeks});

    final String courseId;
    final DateTime examDate;
    final List<PlanWeek> weeks;

    Iterable<PlanItem> get items => weeks.expand((week) => week.items);

    //Topics the plan has already moved up because the student was struggling with them
    Set<String> get weakTopicIds => {
        for (final item in items)
            if (item.weak) item.topicId,
    };

    factory StudyPlan.fromJson(Map<String, dynamic> json) => StudyPlan(
        courseId: '${json['course_id']}',
        examDate: DateTime.parse(json['exam_date'] as String),
        weeks: [
            for (final week in json['weeks'] as List? ?? const [])
                PlanWeek.fromJson(week as Map<String, dynamic>),
        ],
    );

    Map<String, dynamic> toJson() => {
        'course_id': courseId,
        'exam_date': toApiDate(examDate),
        'weeks': [for (final week in weeks) week.toJson()],
    };
}

class PlanWeek {
    const PlanWeek({required this.number, required this.start, required this.end, required this.items});

    final int number;
    final DateTime start;
    final DateTime end;
    final List<PlanItem> items;

    bool contains(DateTime day) {
        final date = dateOnly(day);
        return !date.isBefore(start) && !date.isAfter(end);
    }

    factory PlanWeek.fromJson(Map<String, dynamic> json) => PlanWeek(
        number: (json['number'] as num).toInt(),
        start: DateTime.parse(json['start_date'] as String),
        end: DateTime.parse(json['end_date'] as String),
        items: [
            for (final item in json['items'] as List? ?? const [])
                PlanItem.fromJson(item as Map<String, dynamic>),
        ],
    );

    Map<String, dynamic> toJson() => {
        'number': number,
        'start_date': toApiDate(start),
        'end_date': toApiDate(end),
        'items': [for (final item in items) item.toJson()],
    };
}

class PlanItem {
    const PlanItem({
        required this.id,
        required this.topicId,
        required this.title,
        required this.task,
        this.weak = false,
    });

    final String id;
    final String topicId;
    final String title;
    final String task;
    //True when the topic was moved up because it showed up as weak in practice
    final bool weak;

    factory PlanItem.fromJson(Map<String, dynamic> json) => PlanItem(
        id: '${json['id']}',
        topicId: '${json['topic_id'] ?? ''}',
        title: json['title'] as String? ?? '',
        task: json['task'] as String? ?? '',
        weak: json['weak'] as bool? ?? false,
    );

    Map<String, dynamic> toJson() => {
        'id': id,
        'topic_id': topicId,
        'title': title,
        'task': task,
        'weak': weak,
    };
}
