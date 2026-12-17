import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_mobile/services/api_service.dart';

void main() {
  test('login sends email and password and returns the token', () async {
    ApiService.client = MockClient((request) async {
      expect(request.url.toString(), '${ApiService.baseUrl}/api/login');
      expect(jsonDecode(request.body), {'email': 'juan@example.com', 'password': 'password123'});
      return http.Response(jsonEncode({'message': 'Login successful', 'token': 'abc'}), 200);
    });
    final result = await ApiService.login('juan@example.com', 'password123');
    expect(result['token'], 'abc');
    expect(result['statusCode'], 200);
  });

  test('profile sends the Bearer token', () async {
    ApiService.client = MockClient((request) async {
      expect(request.headers['Authorization'], 'Bearer abc');
      return http.Response(jsonEncode({'fullname': 'Juan', 'email': 'juan@example.com'}), 200);
    });
    final result = await ApiService.getProfile('abc');
    expect(result['fullname'], 'Juan');
  });

  test('an HTML error page from Cloudflare becomes a friendly message', () async {
    ApiService.client = MockClient((_) async => http.Response('<html>530</html>', 530));
    final result = await ApiService.register('Juan', 'juan@example.com', 'password123');
    expect(result['statusCode'], 530);
    expect(result['message'], contains('not reachable'));
  });

  test('no connection gives statusCode 0', () async {
    ApiService.client = MockClient((_) async => throw http.ClientException('offline'));
    final result = await ApiService.login('juan@example.com', 'password123');
    expect(result['statusCode'], 0);
  });
}
