//The week-by-week plan the server builds from the unit's topics and exam date.
//The server doesn't know the practice scores, so the phone moves weak topics up.

import '../../../core/utils/dates.dart';

enum WeekKind {
    //New topics to learn
    study('Study', ''),
    //Left over when there are more weeks than topics
    review('Review', 'No new topics this week. Go back over the ones you found hardest and redo practice questions.'),
    //The last week before the exam
    revision('Revision', 'Revise everything and try full past papers under timed conditions.');

    const WeekKind(this.label, this.advice);

    final String label;
    final String advice;

    static WeekKind fromApi(Object? value) =>
        values.firstWhere((kind) => kind.name == value, orElse: () => WeekKind.study);
}

class StudyPlan {
    const StudyPlan({required this.courseId, required this.examDate, required this.weeks, this.warning});

    final String courseId;
    final DateTime examDate;
    final List<PlanWeek> weeks;
    //Set when the weeks are packed with topics, e.g. "This plan has up to 12 topics a week, which is a lot. ..."
    final String? warning;

    Iterable<PlanItem> get items => weeks.expand((week) => week.items);

    //Topics the plan has moved up because the student was struggling with them
    Set<String> get weakTopicIds => {
        for (final item in items)
            if (item.weak) item.topicId,
    };

    //Moves weak topics into the first week that hasn't ended, so they come up next.
    //A weak topic already in that week stays put and is marked.
    StudyPlan withWeakTopicsFirst(Set<String> weakTopicIds, {DateTime? today}) {
        final day = dateOnly(today ?? DateTime.now());
        final target = weeks.indexWhere((week) => !week.end.isBefore(day));
        if (target == -1 || weakTopicIds.isEmpty) return this;

        final moved = <PlanItem>[];
        final itemsByWeek = <List<PlanItem>>[];
        for (final (index, week) in weeks.indexed) {
            final items = <PlanItem>[];
            for (final item in week.items) {
                if (!weakTopicIds.contains(item.topicId)) {
                    items.add(item);
                } else if (index == target) {
                    items.add(item.asWeak());
                } else {
                    moved.add(item.asWeak());
                }
            }
            itemsByWeek.add(items);
        }
        itemsByWeek[target] = [...moved, ...itemsByWeek[target]];
        return StudyPlan(
            courseId: courseId,
            examDate: examDate,
            warning: warning,
            weeks: [for (final (index, week) in weeks.indexed) week.copyWith(items: itemsByWeek[index])],
        );
    }

    //The server's reply has no course id, so it is passed in
    factory StudyPlan.fromJson(Map<String, dynamic> json, {String? courseId}) => StudyPlan(
        courseId: courseId ?? '${json['course_id']}',
        examDate: DateTime.parse(json['exam_date'] as String),
        warning: json['warning'] as String?,
        weeks: [
            for (final week in json['weeks'] as List? ?? const [])
                PlanWeek.fromJson(week as Map<String, dynamic>),
        ],
    );

    Map<String, dynamic> toJson() => {
        'course_id': courseId,
        'exam_date': toApiDate(examDate),
        'warning': warning,
        'weeks': [for (final week in weeks) week.toJson()],
    };
}

class PlanWeek {
    const PlanWeek({
        required this.number,
        required this.start,
        required this.end,
        required this.items,
        this.kind = WeekKind.study,
    });

    final int number;
    final DateTime start;
    final DateTime end;
    final WeekKind kind;
    final List<PlanItem> items;

    bool contains(DateTime day) {
        final date = dateOnly(day);
        return !date.isBefore(start) && !date.isAfter(end);
    }

    PlanWeek copyWith({required List<PlanItem> items}) =>
        PlanWeek(number: number, start: start, end: end, kind: kind, items: items);

    factory PlanWeek.fromJson(Map<String, dynamic> json) => PlanWeek(
        number: (json['week'] as num).toInt(),
        start: DateTime.parse(json['start_date'] as String),
        end: DateTime.parse(json['end_date'] as String),
        kind: WeekKind.fromApi(json['kind']),
        items: [
            for (final topic in json['topics'] as List? ?? const [])
                PlanItem.fromJson(topic as Map<String, dynamic>),
        ],
    );

    Map<String, dynamic> toJson() => {
        'week': number,
        'start_date': toApiDate(start),
        'end_date': toApiDate(end),
        'kind': kind.name,
        'topics': [for (final item in items) item.toJson()],
    };
}

//One topic to cover in a week. The server sends the topic's id and title; "weak" is added on the phone.
class PlanItem {
    const PlanItem({required this.topicId, required this.title, this.weak = false});

    final String topicId;
    final String title;
    //True when practice showed the student needs more time on this topic
    final bool weak;

    //Ticking off is remembered by this id. A topic moved up as weak gets a new one, so it starts unticked
    //even if the student ticked it off the first time round.
    String get id => weak ? 'weak-$topicId' : topicId;

    String get task => weak
        ? 'Practise this again: your recent answers were weak'
        : 'Read your notes, ask the tutor, then practise';

    PlanItem asWeak() => PlanItem(topicId: topicId, title: title, weak: true);

    factory PlanItem.fromJson(Map<String, dynamic> json) => PlanItem(
        topicId: '${json['id']}',
        title: json['title'] as String? ?? '',
        weak: json['weak'] as bool? ?? false,
    );

    Map<String, dynamic> toJson() => {'id': topicId, 'title': title, 'weak': weak};
}
