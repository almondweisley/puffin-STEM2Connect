//Keeps a queue of changes made offline, like quiz answers, and sends them once the phone is back online

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import 'local_db.dart';

class SyncService {
    SyncService(this._api, this._db);

    final ApiClient _api;
    final LocalDb _db;
    Timer? _timer;
    bool _flushing = false;

    int get pending => _db.box(Boxes.outbox).length;

    //Retries every minute while the app is open
    void start() {
        _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => flush());
        unawaited(flush());
    }

    void stop() {
        _timer?.cancel();
        _timer = null;
    }

    //Saves a POST to send later, then tries to send the queue straight away
    Future<void> enqueue(String path, Map<String, dynamic> body) async {
        await _db.add(Boxes.outbox, {'path': path, 'body': body});
        unawaited(flush());
    }

    //Sends queued changes in order and returns how many are still waiting
    Future<int> flush() async {
        if (_flushing) return pending;
        _flushing = true;
        try {
            final box = _db.box(Boxes.outbox);
            for (final key in box.keys.toList()) {
                final raw = box.get(key);
                if (raw == null) continue;
                final entry = jsonDecode(raw) as Map<String, dynamic>;
                try {
                    await _api.post(entry['path'] as String, data: entry['body']);
                } on DioException catch (error) {
                    final status = error.response?.statusCode;
                    final refused = status != null && status >= 400 && status < 500;
                    //Offline or a server hiccup: keep this and everything after it for the next try
                    if (!refused) break;
                    //The server refused it outright, so drop it rather than block the queue forever
                }
                await box.delete(key);
            }
        } finally {
            _flushing = false;
        }
        return pending;
    }
}

final syncServiceProvider = Provider<SyncService>((ref) {
    final service = SyncService(ref.watch(apiClientProvider), ref.watch(localDbProvider))..start();
    ref.onDispose(service.stop);
    return service;
});

//How many offline changes are still waiting to be sent, updated as the queue changes
final pendingSyncProvider = StreamProvider<int>((ref) async* {
    final box = ref.watch(localDbProvider).box(Boxes.outbox);
    yield box.length;
    await for (final _ in box.watch()) {
        yield box.length;
    }
});
