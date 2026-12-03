import 'package:dio/dio.dart';
import 'package:fitwell_app/core/config.dart';
import 'package:fitwell_app/data/remote/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Regression: without a trailing slash Dio built '.../apiauth/register'.
  test('relative paths resolve under /api', () {
    final dio = ApiClient(token: () => null, onUnauthorized: () {}).dio;
    final uri = RequestOptions(baseUrl: dio.options.baseUrl, path: 'auth/register').uri;
    expect(uri.toString(), '${AppConfig.apiBaseUrl}/auth/register');
  });

  test('HTTP errors become typed, user-friendly ApiExceptions', () {
    DioException bad(int status, Map<String, dynamic> body) => DioException(
          requestOptions: RequestOptions(path: 'plans'),
          type: DioExceptionType.badResponse,
          response: Response(requestOptions: RequestOptions(path: 'plans'), statusCode: status, data: body),
        );

    final validation = ApiException.from(bad(400, {'fieldErrors': {'amountMl': 'Amount must be at least 50 ml'}}));
    expect(validation.kind, ApiErrorKind.validation);
    expect(validation.message, 'Amount must be at least 50 ml');

    final conflict = ApiException.from(bad(409, {'message': 'newer', 'current': {'id': 'x'}}));
    expect(conflict.kind, ApiErrorKind.conflict);
    expect(conflict.current, {'id': 'x'});

    expect(ApiException.from(bad(503, {})).isTransient, isTrue);
    expect(ApiException.from(bad(302, {})).isTransient, isTrue, reason: 'redirect: not an answer from the API');
    final offline = ApiException.from(
        DioException(requestOptions: RequestOptions(path: 'plans'), type: DioExceptionType.connectionError));
    expect(offline.kind, ApiErrorKind.network);
    expect(offline.isTransient, isTrue);
  });
}
