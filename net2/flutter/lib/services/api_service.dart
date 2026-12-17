// NET2 guide, section 14 step 3.
// Copy this file into your Flutter app at lib/services/api_service.dart
// and run:  flutter pub add http
//
// Change baseUrl to YOUR Cloudflare hostname (section 12 step 4).
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  static const String baseUrl = 'https://api.myapp-example.com';

  // If the server is off or the internet is slow, give up after 15 seconds
  // instead of leaving the app loading forever.
  static const Duration _timeout = Duration(seconds: 15);

  static Future<Map<String, dynamic>> register(
    String fullname,
    String email,
    String password,
  ) {
    return _send(() => http.post(
          Uri.parse('$baseUrl/api/register'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'fullname': fullname,
            'email': email,
            'password': password,
          }),
        ));
  }

  static Future<Map<String, dynamic>> login(
    String email,
    String password,
  ) {
    return _send(() => http.post(
          Uri.parse('$baseUrl/api/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'password': password,
          }),
        ));
  }

  static Future<Map<String, dynamic>> getProfile(String token) {
    return _send(() => http.get(
          Uri.parse('$baseUrl/api/profile'),
          headers: {'Authorization': 'Bearer $token'},
        ));
  }

  // Sends the request and always returns a Map with at least a 'message',
  // even when the server is down or Cloudflare returns an HTML error page.
  static Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    try {
      final response = await request().timeout(_timeout);
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        return {...decoded, 'statusCode': response.statusCode};
      }
      return {'message': 'Unexpected server response', 'statusCode': response.statusCode};
    } on TimeoutException {
      return {'message': 'Server took too long to answer. Check your internet.'};
    } on FormatException {
      return {'message': 'Server is not reachable right now. Try again later.'};
    } catch (_) {
      return {'message': 'No connection to the server.'};
    }
  }
}
