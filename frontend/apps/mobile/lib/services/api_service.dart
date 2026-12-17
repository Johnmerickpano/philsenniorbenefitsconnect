// NET2 guide, section 14: the Flutter app talks to the Node/Express API on the
// Ubuntu server (net2/api), through Nginx and the Cloudflare Tunnel.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiService {
  /// ===== CHANGE THE SERVER ADDRESS HERE =====
  /// A Cloudflare Quick Tunnel gets a NEW address every time it restarts.
  /// When that happens, either paste the new address below, or leave this
  /// line alone and build the app with:
  ///   flutter build apk --release --dart-define=API_BASE_URL=https://NEW-ADDRESS.trycloudflare.com
  /// API_BASE_URL also sets the "Check my record" lookup (lib/providers.dart),
  /// so one address works for both. NET2_API_URL, if given, wins for sign in only.
  /// No "/" at the end.
  static const String baseUrl = String.fromEnvironment(
    'NET2_API_URL',
    defaultValue: String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'https://stage-periodic-broadcasting-shots.trycloudflare.com',
    ),
  );

  /// Give up after 15 seconds instead of loading forever when the server is off.
  static const Duration _timeout = Duration(seconds: 15);

  /// Lets the tests swap in a fake server. The app always uses the real one.
  static http.Client client = http.Client();

  /// POST /api/register. 201 = created, 409 = email already registered.
  static Future<Map<String, dynamic>> register(String fullname, String email, String password) {
    return _send(
      () => client.post(
        Uri.parse('$baseUrl/api/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'fullname': fullname, 'email': email, 'password': password}),
      ),
    );
  }

  /// POST /api/login. On success the answer has 'token' and 'user'.
  static Future<Map<String, dynamic>> login(String email, String password) {
    return _send(
      () => client.post(
        Uri.parse('$baseUrl/api/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      ),
    );
  }

  /// GET /api/profile with the token from login.
  static Future<Map<String, dynamic>> getProfile(String token) {
    return _send(() => client.get(Uri.parse('$baseUrl/api/profile'), headers: {'Authorization': 'Bearer $token'}));
  }

  /// Sends the request and always returns a Map with 'statusCode' (0 when the
  /// server could not be reached) and a 'message', even when the server is
  /// down or Cloudflare returns an HTML error page.
  static Future<Map<String, dynamic>> _send(Future<http.Response> Function() request) async {
    try {
      final response = await request().timeout(_timeout);
      Object? decoded;
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        decoded = null;
      }
      if (decoded is Map<String, dynamic>) {
        return {...decoded, 'statusCode': response.statusCode};
      }
      return {
        'message': 'The server is not reachable right now. Please try again later.',
        'statusCode': response.statusCode,
      };
    } on TimeoutException {
      return {'message': 'The server took too long to answer. Please check your internet.', 'statusCode': 0};
    } catch (_) {
      return {'message': 'No connection to the server. Please check your internet.', 'statusCode': 0};
    }
  }
}
