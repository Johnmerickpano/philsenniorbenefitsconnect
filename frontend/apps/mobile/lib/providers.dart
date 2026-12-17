// Application state for the senior citizen app (Riverpod).

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'payout_watch.dart';
import 'proxy_watch.dart';

/// API base URL, set at build time:
///   flutter run --dart-define-from-file=config/dev.json
/// Android emulator: http://10.0.2.2:8080 · Real phone: http://PC-LAN-IP:8080 · Production: https://...
/// Deployed backend: copy config/cloud.example.json to config/cloud.json, set the URL, then
///   flutter build apk --release --dart-define-from-file=config/cloud.json
/// The app talks to this backend API directly (never to the database, never via the OSCA website),
/// so it keeps working while the website is offline.
const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8080');

/// Overridden in main() with the loaded instance.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

/// Tells when a senior's payout schedule changed since this phone last showed it.
final payoutWatchProvider = Provider<PayoutWatch>((ref) => PayoutWatch(ref.watch(sharedPreferencesProvider)));

/// Tells when the representative request changed since this phone last showed it.
final proxyWatchProvider = Provider<ProxyWatch>((ref) => ProxyWatch(ref.watch(sharedPreferencesProvider)));

/// The OSCA ID and birth date of the record being viewed. Kept in memory only
/// (never saved on the phone); needed to ask for the representative status.
typedef SeniorLogin = ({String oscaId, String birthDate});

/// The representative card and latest request of one senior (refreshed on open).
final proxyStatusProvider = FutureProvider.autoDispose.family<ProxyStatus, SeniorLogin>(
  (ref, login) => ref.read(lookupApiProvider).proxyStatus(oscaId: login.oscaId, birthDate: login.birthDate),
);

class LanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() => AppLanguage.fromCode(ref.read(sharedPreferencesProvider).getString('language'));

  void set(AppLanguage language) {
    state = language;
    ref.read(sharedPreferencesProvider).setString('language', language.code);
  }
}

final languageProvider = NotifierProvider<LanguageNotifier, AppLanguage>(LanguageNotifier.new);

/// The public lookup endpoint (the app's only API call).
final lookupApiProvider = Provider<LookupApi>(
  (ref) => LookupApi(ApiClient(baseUrl: apiBaseUrl, timeout: const Duration(seconds: 20))),
);

/// State of one record lookup: idle (null), loading, the result, or an error
/// (an [ApiException] the home screen turns into a friendly message).
class LookupController extends AsyncNotifier<LookupResult?> {
  /// Synchronous so the screen starts idle (AsyncData(null)), not loading.
  @override
  FutureOr<LookupResult?> build() => null;

  Future<void> lookup({required String oscaId, required String birthDate}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => ref.read(lookupApiProvider).lookup(oscaId: oscaId, birthDate: birthDate));
  }

  /// Back to idle (after showing the result, or when the user edits the form).
  void reset() => state = const AsyncData(null);
}

final lookupProvider = AsyncNotifierProvider<LookupController, LookupResult?>(LookupController.new);
