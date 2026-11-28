//Talks to the Puffin backend. Point it at a server with --dart-define=API_URL=https://example.com/api
//Every request carries the student's login token. An expired token is renewed once and the request sent again.

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_tokens.dart';
import 'endpoints.dart';

class ApiClient {
    //Tests pass an adapter that answers requests without a server
    ApiClient({String? baseUrl, AuthTokens? tokens, HttpClientAdapter? adapter})
        : _dio = Dio(BaseOptions(
              baseUrl: baseUrl ?? _defaultBaseUrl(),
              //In a browser Dio counts the wait for the first response as connecting, and a
              //sleeping server on Render's free plan takes about a minute to answer
              connectTimeout: kIsWeb ? const Duration(seconds: 75) : const Duration(seconds: 10),
              //AI answers and file uploads can take a while
              receiveTimeout: const Duration(seconds: 90),
          )) {
        if (adapter != null) _dio.httpClientAdapter = adapter;
        if (tokens != null) _dio.interceptors.add(_AuthInterceptor(_dio, tokens));
    }

    final Dio _dio;

    String get baseUrl => _dio.options.baseUrl;

    Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
        final response = await _dio.get<dynamic>(path, queryParameters: query);
        return response.data;
    }

    //[timeout] replaces the usual wait for a reply, for requests the server works on for a long time
    Future<dynamic> post(String path, {Object? data, ProgressCallback? onSendProgress, Duration? timeout}) async {
        final response = await _dio.post<dynamic>(
            path,
            data: data,
            onSendProgress: onSendProgress,
            options: timeout == null ? null : Options(receiveTimeout: timeout),
        );
        return response.data;
    }

    Future<dynamic> patch(String path, {Object? data}) async {
        final response = await _dio.patch<dynamic>(path, data: data);
        return response.data;
    }

    Future<void> delete(String path) async {
        await _dio.delete<dynamic>(path);
    }
}

//Without API_URL the app expects a local Django dev server.
//The Android emulator reaches the computer it runs on at 10.0.2.2.
String _defaultBaseUrl() {
    const fromBuild = String.fromEnvironment('API_URL');
    if (fromBuild.isNotEmpty) return fromBuild;
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return isAndroid ? 'http://10.0.2.2:8000/api' : 'http://localhost:8000/api';
}

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(tokens: ref.watch(authTokensProvider)));

//Signing up, signing in and renewing work without a token, and a 401 from them must not start a renewal
bool _isAccountPath(String path) =>
    path == Endpoints.register || path == Endpoints.login || path == Endpoints.refreshToken;

//Adds the access token to each request. When the server says it has expired, renews it once and retries.
//Queued, so requests that fail together wait for one renewal instead of each starting their own.
class _AuthInterceptor extends QueuedInterceptor {
    //Renewals and retries go through a second client without this interceptor, so they can't queue behind themselves
    _AuthInterceptor(Dio dio, this._tokens) : _plain = Dio(dio.options)..httpClientAdapter = dio.httpClientAdapter;

    final Dio _plain;
    final AuthTokens _tokens;

    @override
    void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
        final access = _tokens.access;
        if (access != null && !_isAccountPath(options.path)) options.headers['Authorization'] = 'Bearer $access';
        handler.next(options);
    }

    @override
    Future<void> onError(DioException error, ErrorInterceptorHandler handler) async {
        final request = error.requestOptions;
        final refresh = _tokens.refresh;
        if (error.response?.statusCode != 401 || refresh == null || _isAccountPath(request.path)) {
            return handler.next(error);
        }
        //Skipped when another request renewed the token while this one waited in the queue
        final access = _tokens.access;
        if (access == null || request.headers['Authorization'] == 'Bearer $access') {
            try {
                final response = await _plain.post<dynamic>(Endpoints.refreshToken, data: {'refresh': refresh});
                await _tokens.save(access: (response.data as Map)['access'] as String);
            } on DioException catch (renewError) {
                //The refresh token has run out too, so the student has to sign in again
                if (renewError.response?.statusCode == 401) {
                    await _tokens.clear();
                    return handler.next(error);
                }
                return handler.next(renewError);
            }
        }
        request.headers['Authorization'] = 'Bearer ${_tokens.access}';
        //An upload's form can only be sent once, so the retry sends a copy
        final body = request.data;
        if (body is FormData) request.data = body.clone();
        try {
            handler.resolve(await _plain.fetch<dynamic>(request));
        } on DioException catch (retryError) {
            handler.next(retryError);
        }
    }
}

//True when a request failed because there is no connection, not because the server refused it
bool isOffline(Object error) =>
    error is DioException &&
    (error.type == DioExceptionType.connectionError || error.type == DioExceptionType.connectionTimeout);

//The server's checks on each field, e.g. {"password": ["This password is too short."]}
//becomes {"password": "This password is too short."}
Map<String, String> fieldErrors(Object error) {
    final data = error is DioException ? error.response?.data : null;
    if (data is! Map) return const {};
    return {
        for (final MapEntry(:key, :value) in data.entries)
            if (key != 'detail' && value is List && value.isNotEmpty && value.first is String) '$key': value.first as String,
    };
}

//Turns a failed request into a sentence a student can act on
String describeError(Object error) {
    if (error is! DioException) return 'Something went wrong. Please try again.';
    if (isOffline(error)) return "Can't reach Puffin. Check your data or Wi-Fi and try again.";
    switch (error.type) {
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
            return 'Puffin took too long to respond. Please try again.';
        case DioExceptionType.badResponse:
            final status = error.response?.statusCode;
            if (status == 401) return 'Your login has run out. Please sign in again.';
            final data = error.response?.data;
            final detail = data is Map ? data['detail'] : null;
            if (detail is String) return detail;
            //A 404 without a message means the server has no such path, e.g. a feature it doesn't have yet
            if (status == 404) return "Puffin's server can't do this yet. It will work once the server is updated.";
            return fieldErrors(error).values.firstOrNull ?? 'The server had a problem ($status). Please try again.';
        default:
            return 'Something went wrong. Please try again.';
    }
}
