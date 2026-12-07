import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'http_client_stub.dart' if (dart.library.js_interop) 'http_client_web.dart';

/// An API error with the server's message and per-field messages.
class ApiException implements Exception {
  ApiException(this.status, this.message, {this.fields = const {}, this.retryAfter});

  /// 0 = network failure (no response).
  final int status;
  final String message;
  final Map<String, String> fields;

  /// For 429 responses: how long to wait before trying again.
  final Duration? retryAfter;

  bool get isNetwork => status == 0;
  bool get isUnauthorized => status == 401;
  bool get isForbidden => status == 403;
  bool get isNotFound => status == 404;
  bool get isRateLimited => status == 429;

  @override
  String toString() => message;
}

/// A downloaded file.
class DownloadedFile {
  DownloadedFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Low-level JSON client for the PhilSenior Benefits Connect API.
class ApiClient {
  ApiClient({required String baseUrl, http.Client? httpClient, this.timeout = const Duration(seconds: 30)})
    : baseUrl = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl,
      _http = httpClient ?? createHttpClient();

  final String baseUrl;
  final Duration timeout;
  final http.Client _http;

  /// Called when the session cannot be refreshed (redirect to /login).
  void Function()? onSessionExpired;

  /// Set by the dashboard: browser requests carry this header (CSRF protection).
  Map<String, String> defaultHeaders = const {};

  Future<void>? _refreshing;

  Uri uri(String path, [Map<String, Object?>? query]) {
    final params = <String, String>{};
    query?.forEach((key, value) {
      if (value != null && '$value'.isNotEmpty) params[key] = '$value';
    });
    return Uri.parse('$baseUrl$path').replace(queryParameters: params.isEmpty ? null : params);
  }

  Future<http.Response> _send(
    String method,
    String path, {
    Map<String, Object?>? query,
    Object? body,
    bool retried = false,
    Duration? wait,
  }) async {
    final request = http.Request(method, uri(path, query))..headers.addAll(defaultHeaders);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(wait ?? timeout));
    } on TimeoutException {
      throw ApiException(0, 'The server took too long to respond. Please try again.');
    } catch (_) {
      throw ApiException(0, 'Cannot reach the server. Check your internet connection and try again.');
    }
    if (response.statusCode == 401 && !retried && !path.startsWith('/api/v1/auth/')) {
      if (await _refresh()) return _send(method, path, query: query, body: body, retried: true, wait: wait);
      onSessionExpired?.call();
    }
    return response;
  }

  /// Rotates the session cookies once, sharing one refresh between callers.
  Future<bool> _refresh() async {
    _refreshing ??= () async {
      try {
        final response = await _http.post(uri('/api/v1/auth/refresh'), headers: defaultHeaders).timeout(timeout);
        if (response.statusCode != 200) throw ApiException(response.statusCode, 'expired');
      } finally {
        Future<void>.delayed(Duration.zero, () => _refreshing = null);
      }
    }();
    try {
      await _refreshing;
      return true;
    } catch (_) {
      return false;
    }
  }

  dynamic _decode(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    final dynamic json = text.isEmpty
        ? null
        : (() {
            try {
              return jsonDecode(text);
            } catch (_) {
              return null;
            }
          })();
    if (response.statusCode >= 200 && response.statusCode < 300) return json;
    var message = 'Something went wrong (${response.statusCode}).';
    var fields = <String, String>{};
    if (json is Map) {
      if (json['error'] is String) message = json['error'] as String;
      if (json['fields'] is Map) {
        fields = (json['fields'] as Map).map((k, v) => MapEntry('$k', '$v'));
      }
    }
    if (response.statusCode == 401 && message.contains('token')) {
      message = 'Your session has ended. Please sign in again.';
    }
    final retrySeconds =
        (json is Map ? json['retry_after_seconds'] : null) as num? ??
        int.tryParse(response.headers['retry-after'] ?? '');
    throw ApiException(
      response.statusCode,
      message,
      fields: fields,
      retryAfter: retrySeconds == null ? null : Duration(seconds: retrySeconds.toInt()),
    );
  }

  Future<dynamic> get(String path, [Map<String, Object?>? query]) async =>
      _decode(await _send('GET', path, query: query));
  Future<dynamic> post(String path, [Object? body]) async => _decode(await _send('POST', path, body: body ?? {}));
  Future<dynamic> put(String path, Object body) async => _decode(await _send('PUT', path, body: body));
  Future<dynamic> patch(String path, Object body) async => _decode(await _send('PATCH', path, body: body));
  Future<dynamic> delete(String path) async => _decode(await _send('DELETE', path));

  /// GET a binary file (Excel export). [wait] overrides the usual timeout for
  /// files the server takes long to build (full backup).
  Future<DownloadedFile> download(String path, [Map<String, Object?>? query, Duration? wait]) async {
    final response = await _send('GET', path, query: query, wait: wait);
    if (response.statusCode != 200) _decode(response);
    final disposition = response.headers['content-disposition'] ?? '';
    final match = RegExp(r'filename="?([^";]+)"?').firstMatch(disposition);
    return DownloadedFile(match?.group(1) ?? 'download.xlsx', response.bodyBytes);
  }

  /// Multipart upload of one file (masterlist import, backup restore), with
  /// optional extra form fields.
  Future<dynamic> upload(
    String path,
    String field,
    String fileName,
    Uint8List bytes, {
    Map<String, String> fields = const {},
  }) async {
    Future<http.Response> send() async {
      final request = http.MultipartRequest('POST', uri(path))
        ..headers.addAll(defaultHeaders)
        ..fields.addAll(fields)
        ..files.add(http.MultipartFile.fromBytes(field, bytes, filename: fileName));
      try {
        return await http.Response.fromStream(await _http.send(request).timeout(const Duration(minutes: 10)));
      } catch (_) {
        throw ApiException(0, 'The upload failed. Check your connection and try again.');
      }
    }

    var response = await send();
    if (response.statusCode == 401 && await _refresh()) response = await send();
    return _decode(response);
  }
}
