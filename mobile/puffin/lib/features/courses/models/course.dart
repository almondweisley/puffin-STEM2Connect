//A unit the student is studying: its uploaded files and the topics found in the course outline.
//The JSON matches the backend, which sends units, files and topics from separate endpoints.

import '../../../core/utils/dates.dart';

enum FileKind {
    outline('outline', 'Course outline'),
    notes('notes', 'Lecture notes'),
    pastPaper('past_paper', 'Past paper');

    const FileKind(this.apiName, this.label);

    final String apiName;
    final String label;

    static FileKind fromApi(Object? value) =>
        values.firstWhere((kind) => kind.apiName == value, orElse: () => FileKind.notes);
}

class Course {
    const Course({
        required this.id,
        required this.code,
        required this.title,
        this.examDate,
        this.files = const [],
        this.topics = const [],
    });

    final String id;
    final String code;
    final String title;
    final DateTime? examDate;
    final List<CourseFile> files;
    final List<Topic> topics;

    String get displayName => code.isEmpty ? title : '$code · $title';

    Topic? topic(String topicId) {
        for (final topic in topics) {
            if (topic.id == topicId) return topic;
        }
        return null;
    }

    Course copyWith({DateTime? examDate, List<CourseFile>? files, List<Topic>? topics}) => Course(
        id: id,
        code: code,
        title: title,
        examDate: examDate ?? this.examDate,
        files: files ?? this.files,
        topics: topics ?? this.topics,
    );

    //The backend calls the unit's title its "name"
    factory Course.fromJson(Map<String, dynamic> json) => Course(
        id: '${json['id']}',
        code: json['code'] as String? ?? '',
        title: json['name'] as String? ?? '',
        examDate: parseDate(json['exam_date']),
        files: [
            for (final file in json['files'] as List? ?? const [])
                CourseFile.fromJson(file as Map<String, dynamic>),
        ],
        topics: [
            for (final topic in json['topics'] as List? ?? const [])
                Topic.fromJson(topic as Map<String, dynamic>),
        ],
    );

    Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': title,
        'exam_date': examDate == null ? null : toApiDate(examDate!),
        'files': [for (final file in files) file.toJson()],
        'topics': [for (final topic in topics) topic.toJson()],
    };
}

//The server reads each file while it is uploaded. Only ready files are used by the tutor and for topics.
enum FileStatus {
    processing,
    ready,
    failed;

    static FileStatus fromApi(Object? value) =>
        values.firstWhere((status) => status.name == value, orElse: () => FileStatus.processing);
}

class CourseFile {
    const CourseFile({
        required this.id,
        required this.name,
        required this.kind,
        this.pages = 0,
        this.status = FileStatus.ready,
        this.error = '',
    });

    final String id;
    final String name;
    final FileKind kind;
    final int pages;
    final FileStatus status;
    //Why the server couldn't read the file, e.g. "This PDF is password-protected."
    final String error;

    factory CourseFile.fromJson(Map<String, dynamic> json) => CourseFile(
        id: '${json['id']}',
        name: json['original_name'] as String? ?? '',
        kind: FileKind.fromApi(json['kind']),
        pages: (json['page_count'] as num?)?.toInt() ?? 0,
        status: FileStatus.fromApi(json['status']),
        error: json['error_message'] as String? ?? '',
    );

    Map<String, dynamic> toJson() => {
        'id': id,
        'original_name': name,
        'kind': kind.apiName,
        'page_count': pages,
        'status': status.name,
        'error_message': error,
    };
}

//One entry in the syllabus map
class Topic {
    const Topic({required this.id, required this.title, this.summary = ''});

    final String id;
    final String title;
    final String summary;

    factory Topic.fromJson(Map<String, dynamic> json) => Topic(
        id: '${json['id']}',
        title: json['title'] as String? ?? '',
        summary: json['description'] as String? ?? '',
    );

    Map<String, dynamic> toJson() => {'id': id, 'title': title, 'description': summary};
}

//A page in the student's own notes that an answer or question was drawn from
class NoteSource {
    const NoteSource({required this.fileName, required this.page, this.snippet = ''});

    final String fileName;
    final int page;
    final String snippet;

    String get label => '$fileName · p. $page';

    factory NoteSource.fromJson(Map<String, dynamic> json) => NoteSource(
        fileName: json['file_name'] as String? ?? '',
        page: (json['page'] as num?)?.toInt() ?? 0,
        snippet: json['snippet'] as String? ?? '',
    );

    Map<String, dynamic> toJson() => {'file_name': fileName, 'page': page, 'snippet': snippet};
}
