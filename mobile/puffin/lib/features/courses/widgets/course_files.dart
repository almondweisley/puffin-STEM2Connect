//Picking course files to upload, and how each kind of file is shown

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/courses_repository.dart';
import '../models/course.dart';

//PDFs, or photos of handwritten notes
const _allowedExtensions = ['pdf', 'jpg', 'jpeg', 'png'];

//Opens the system file picker. A unit has one outline, but any number of notes and past papers.
Future<List<UploadFile>> pickCourseFiles(FileKind kind) async {
    final picked = kind == FileKind.outline
        ? [?await FilePicker.pickFile(type: FileType.custom, allowedExtensions: _allowedExtensions)]
        : await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: _allowedExtensions);
    return [
        for (final file in picked)
            UploadFile(
                name: file.name,
                kind: kind,
                size: await file.length() ?? 0,
                path: file.path,
                //The web and Android content links have no file path, so send the bytes instead
                bytes: file.path == null ? await file.readAsBytes() : null,
            ),
    ];
}

IconData fileKindIcon(FileKind kind) => switch (kind) {
    FileKind.outline => Icons.list_alt,
    FileKind.notes => Icons.description_outlined,
    FileKind.pastPaper => Icons.history_edu_outlined,
};

String fileKindHelp(FileKind kind) => switch (kind) {
    FileKind.outline => 'Lists the topics. Puffin builds your plan from it.',
    FileKind.notes => 'Lecture notes or handouts. The tutor answers from these.',
    FileKind.pastPaper => 'Practice questions are written in their style.',
};

//e.g. "340 KB" or "1.2 MB"
String formatFileSize(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
