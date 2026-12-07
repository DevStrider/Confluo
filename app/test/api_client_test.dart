import 'dart:convert';

import 'package:confluo/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('ApiClient maps status codes to error kinds', () async {
    Future<ApiErrorKind> kindFor(int status) async {
      final client = ApiClient(
        client: MockClient((_) async => http.Response(jsonEncode({'error': 'nope'}), status)),
      );
      try {
        await client.getJson(Uri.parse('https://server.test'));
      } on ApiException catch (e) {
        return e.kind;
      }
      throw StateError('no error');
    }

    expect(await kindFor(401), ApiErrorKind.unauthorized);
    expect(await kindFor(402), ApiErrorKind.paymentRequired);
    expect(await kindFor(429), ApiErrorKind.rateLimited);
    expect(await kindFor(503), ApiErrorKind.server);
  });
}
