//Talks to the Puffin backend. Point it at a server with --dart-define=API_URL=https://example.com/api

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ApiClient {
    ApiClient({String? baseUrl})
        : _dio = Dio(BaseOptions(
              baseUrl: baseUrl ?? _defaultBaseUrl(),
              connectTimeout: const Duration(seconds: 10),
              //AI answers and file uploads can take a while
              receiveTimeout: const Duration(seconds: 90),
          ));

    final Dio _dio;

    String get baseUrl => _dio.options.baseUrl;

    Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
        final response = await _dio.get<dynamic>(path, queryParameters: query);
        return response.data;
    }

    Future<dynamic> post(String path, {Object? data, ProgressCallback? onSendProgress}) async {
        final response = await _dio.post<dynamic>(path, data: data, onSendProgress: onSendProgress);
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

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

//True when a request failed because there is no connection, not because the server refused it
bool isOffline(Object error) =>
    error is DioException &&
    (error.type == DioExceptionType.connectionError || error.type == DioExceptionType.connectionTimeout);

//Turns a failed request into a sentence a student can act on
String describeError(Object error) {
    if (error is! DioException) return 'Something went wrong. Please try again.';
    if (isOffline(error)) return "Can't reach Puffin. Check your data or Wi-Fi and try again.";
    switch (error.type) {
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
            return 'Puffin took too long to respond. Please try again.';
        case DioExceptionType.badResponse:
            final data = error.response?.data;
            final detail = data is Map ? data['detail'] : null;
            return detail is String
                ? detail
                : 'The server had a problem (${error.response?.statusCode}). Please try again.';
        default:
            return 'Something went wrong. Please try again.';
    }
}
