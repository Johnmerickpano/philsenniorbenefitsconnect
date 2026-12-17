// NET2 guide, section 14: keep the login token in the phone's secure storage
// (Android Keystore / iOS Keychain), never in plain SharedPreferences.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenStorage {
  static const _key = 'net2_auth_token';
  static const _storage = FlutterSecureStorage();

  static Future<void> save(String token) => _storage.write(key: _key, value: token);

  static Future<String?> read() => _storage.read(key: _key);

  static Future<void> clear() => _storage.delete(key: _key);
}
