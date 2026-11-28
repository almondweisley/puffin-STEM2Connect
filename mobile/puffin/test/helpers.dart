//Shared test setup: a fake API and a throwaway offline store

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:puffin/core/api/api_client.dart';
import 'package:puffin/core/api/auth_tokens.dart';
import 'package:puffin/core/storage/local_db.dart';
import 'package:puffin/features/auth/data/auth_repository.dart';

//Answers requests with the given handlers. With no handler it behaves as if the phone is offline.
class FakeApi extends ApiClient {
    FakeApi({this.onGet, this.onPost, this.onPatch}) : super(baseUrl: 'http://puffin.test/api');

    Object? Function(String path)? onGet;
    Object? Function(String path, Object? data)? onPost;
    Object? Function(String path, Object? data)? onPatch;
    final posted = <String>[];
    final patched = <String>[];
    final deleted = <String>[];

    @override
    Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
        if (onGet == null) throw offline(path);
        return onGet!(path);
    }

    @override
    Future<dynamic> post(String path, {Object? data, ProgressCallback? onSendProgress, Duration? timeout}) async {
        posted.add(path);
        if (onPost == null) throw offline(path);
        return onPost!(path, data);
    }

    @override
    Future<dynamic> patch(String path, {Object? data}) async {
        patched.add(path);
        if (onPatch == null) throw offline(path);
        return onPatch!(path, data);
    }

    @override
    Future<void> delete(String path) async => deleted.add(path);
}

DioException offline(String path) =>
    DioException.connectionError(requestOptions: RequestOptions(path: path), reason: 'No connection in tests');

//[data] is the server's JSON reply, e.g. {"detail": "..."} or field errors
DioException refused(String path, int status, {Object? data}) => DioException.badResponse(
    statusCode: status,
    requestOptions: RequestOptions(path: path),
    response: Response(requestOptions: RequestOptions(path: path), statusCode: status, data: data),
);

//Stands in for the network under a real ApiClient, so its token handling can be tested.
//[handle] gets each request and returns the status code and JSON body to answer with.
class FakeAdapter implements HttpClientAdapter {
    FakeAdapter(this.handle);

    final (int, Object?) Function(RequestOptions request) handle;
    //Each request as "METHOD /path token", where token is the Authorization header or "-"
    final sent = <String>[];

    @override
    Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
        sent.add('${options.method} ${options.path} ${options.headers['Authorization'] ?? '-'}');
        final (status, body) = handle(options);
        return ResponseBody.fromString(
            jsonEncode(body),
            status,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
    }

    @override
    void close({bool force = false}) {}
}

//Opens the Hive boxes in memory, once per test file. Real file writes never finish
//inside widget tests, because those run on a fake clock.
Future<LocalDb> openTestDb() async {
    await LocalDb.instance.open(inMemory: true);
    return LocalDb.instance;
}

Future<void> clearTestDb(LocalDb db) async {
    for (final name in Boxes.all) {
        await db.box(name).clear();
    }
}

//Saves a login on the phone, so the app opens past the sign in screen
Future<void> signInForTests(LocalDb db, {String email = 'student@uni.ac.ke'}) =>
    AuthRepository(FakeApi(), db, AuthTokens(db)).startSession(email, (access: 'access-1', refresh: 'refresh-1'));
