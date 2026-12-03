import 'package:dio/dio.dart';

import '../../core/config.dart';

enum ApiErrorKind { network, timeout, unauthorized, validation, conflict, notFound, server, unknown }

/// Any API failure, with a message safe to show the user.
class ApiException implements Exception {
  ApiException(this.kind, this.message, {this.statusCode, this.fieldErrors = const {}, this.current});

  final ApiErrorKind kind;
  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;

  /// Server copy of the record when a 409 conflict was returned.
  final Map<String, dynamic>? current;

  /// Offline, timeout or 5xx: worth retrying later.
  bool get isTransient =>
      kind == ApiErrorKind.network || kind == ApiErrorKind.timeout || kind == ApiErrorKind.server;

  @override
  String toString() => message;

  factory ApiException.from(Object error) {
    if (error is ApiException) return error;
    if (error is! DioException) return ApiException(ApiErrorKind.unknown, 'Unexpected error: $error');

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(ApiErrorKind.timeout, 'The server took too long to respond');
      case DioExceptionType.connectionError:
        return ApiException(ApiErrorKind.network, 'Cannot reach the FitWell server. Check your connection.');
      case DioExceptionType.badResponse:
        break;
      default:
        return ApiException(ApiErrorKind.network, 'Network error. Please try again.');
    }

    final status = error.response?.statusCode ?? 0;
    final data = error.response?.data;
    final body = data is Map<String, dynamic> ? data : const <String, dynamic>{};
    final serverMessage = body['message'] as String?;
    final fields = (body['fieldErrors'] as Map?)?.map((k, v) => MapEntry('$k', '$v')) ?? const {};

    return switch (status) {
      400 => ApiException(ApiErrorKind.validation,
          fields.isNotEmpty ? fields.values.first : (serverMessage ?? 'Invalid request'),
          statusCode: status, fieldErrors: fields),
      401 => ApiException(ApiErrorKind.unauthorized, serverMessage ?? 'Please sign in again', statusCode: status),
      404 => ApiException(ApiErrorKind.notFound, serverMessage ?? 'Not found', statusCode: status),
      409 => ApiException(ApiErrorKind.conflict, serverMessage ?? 'Conflict',
          statusCode: status, current: body['current'] as Map<String, dynamic>?),
      // 5xx, plus answers that did not come from the API itself (redirects, rate limits).
      >= 500 || < 400 || 408 || 429 =>
        ApiException(ApiErrorKind.server, 'The server had a problem. Try again later.', statusCode: status),
      _ => ApiException(ApiErrorKind.unknown, serverMessage ?? 'Request failed ($status)', statusCode: status),
    };
  }
}

/// Adds the JWT to every request and turns failures into [ApiException].
class ApiClient {
  ApiClient({required String? Function() token, required void Function() onUnauthorized, Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              // Must end with '/', or Dio builds '.../apiplans'.
              baseUrl: AppConfig.apiBaseUrl.endsWith('/') ? AppConfig.apiBaseUrl : '${AppConfig.apiBaseUrl}/',
              connectTimeout: AppConfig.connectTimeout,
              receiveTimeout: AppConfig.receiveTimeout,
              sendTimeout: AppConfig.receiveTimeout,
              contentType: Headers.jsonContentType,
              responseType: ResponseType.json,
            )) {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final t = token();
        if (t != null) options.headers['Authorization'] = 'Bearer $t';
        handler.next(options);
      },
      onError: (e, handler) {
        // An expired/invalid token on any non-auth call ends the session.
        if (e.response?.statusCode == 401 && !e.requestOptions.path.startsWith('auth/')) onUnauthorized();
        handler.next(e);
      },
    ));
  }

  final Dio _dio;

  /// Exposed for the URL regression test.
  Dio get dio => _dio;

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get(path, queryParameters: query));

  Future<dynamic> post(String path, Object? body) => _send(() => _dio.post(path, data: body));

  Future<dynamic> put(String path, Object? body) => _send(() => _dio.put(path, data: body));

  Future<void> delete(String path) => _send(() => _dio.delete(path), emptyOk: true);

  Future<dynamic> _send(Future<Response<dynamic>> Function() call, {bool emptyOk = false}) async {
    try {
      final data = (await call()).data;
      if (data is Map || data is List || (emptyOk && (data == null || data == ''))) return data;
      // A 200 that is not JSON did not come from the API, e.g. a Wi-Fi login page.
      throw ApiException(ApiErrorKind.server, 'Unexpected reply from the server. Check your connection and try again.');
    } catch (e) {
      throw ApiException.from(e);
    }
  }
}
