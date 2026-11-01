//Shared test setup: a fake API and a throwaway offline store

import 'package:dio/dio.dart';
import 'package:puffin/core/api/api_client.dart';
import 'package:puffin/core/storage/local_db.dart';

//Answers requests with the given handlers. With no handler it behaves as if the phone is offline.
class FakeApi extends ApiClient {
    FakeApi({this.onGet, this.onPost}) : super(baseUrl: 'http://puffin.test/api');

    Object? Function(String path)? onGet;
    Object? Function(String path, Object? data)? onPost;
    final posted = <String>[];

    @override
    Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
        if (onGet == null) throw offline(path);
        return onGet!(path);
    }

    @override
    Future<dynamic> post(String path, {Object? data, ProgressCallback? onSendProgress}) async {
        posted.add(path);
        if (onPost == null) throw offline(path);
        return onPost!(path, data);
    }

    @override
    Future<void> delete(String path) async {}
}

DioException offline(String path) =>
    DioException.connectionError(requestOptions: RequestOptions(path: path), reason: 'No connection in tests');

DioException refused(String path, int status) => DioException.badResponse(
    statusCode: status,
    requestOptions: RequestOptions(path: path),
    response: Response(requestOptions: RequestOptions(path: path), statusCode: status),
);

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
