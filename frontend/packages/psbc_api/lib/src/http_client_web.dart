import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// Web: send the httpOnly session cookies with every request.
http.Client createHttpClient() => BrowserClient()..withCredentials = true;
