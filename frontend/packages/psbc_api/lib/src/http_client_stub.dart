import 'package:http/http.dart' as http;

/// Native platforms: a plain client (the senior citizen app needs no cookies).
http.Client createHttpClient() => http.Client();
