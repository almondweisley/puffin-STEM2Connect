//Offline storage. Everything is saved on the phone as JSON strings in Hive boxes,
//so courses, plans, chats, quizzes and flashcards still open without data bundles.

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

//One box per kind of data. Most are keyed by course id.
class Boxes {
    Boxes._();//private constructor, this class holds only static values

    static const courses = 'courses';
    static const plans = 'plans';
    static const planProgress = 'plan_progress';
    static const chats = 'chats';
    static const questions = 'questions';
    static const flashcards = 'flashcards';
    //Every answer the student has given, used to find weak topics
    static const answers = 'answers';
    //Changes made offline that still have to reach the server
    static const outbox = 'outbox';
    static const settings = 'settings';

    static const all = [courses, plans, planProgress, chats, questions, flashcards, answers, outbox, settings];
}

class LocalDb {
    LocalDb._();

    static final instance = LocalDb._();

    //Tests pass a temporary [path]; the app uses the platform's app data folder
    Future<void> open({String? path}) async {
        if (path == null) {
            await Hive.initFlutter('puffin');
        } else {
            Hive.init(path);
        }
        for (final name in Boxes.all) {
            await Hive.openBox<String>(name);
        }
    }

    Box<String> box(String name) => Hive.box<String>(name);

    dynamic read(String boxName, String key) {
        final raw = box(boxName).get(key);
        return raw == null ? null : jsonDecode(raw);
    }

    Iterable<dynamic> readAll(String boxName) => box(boxName).values.map(jsonDecode);

    Future<void> write(String boxName, String key, Object? value) => box(boxName).put(key, jsonEncode(value));

    //Appends to a box that uses automatic keys, like answers and the outbox
    Future<int> add(String boxName, Object? value) => box(boxName).add(jsonEncode(value));

    Future<void> delete(String boxName, Object key) => box(boxName).delete(key);
}

final localDbProvider = Provider<LocalDb>((ref) => LocalDb.instance);
