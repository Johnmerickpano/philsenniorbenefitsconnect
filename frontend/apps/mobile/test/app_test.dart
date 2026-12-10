import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_mobile/home_screen.dart';
import 'package:psbc_mobile/payout_watch.dart';
import 'package:psbc_mobile/privacy_screen.dart';
import 'package:psbc_mobile/providers.dart';
import 'package:psbc_mobile/result_screen.dart';
import 'package:psbc_mobile/splash_screen.dart';
import 'package:psbc_ui/psbc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app under test with a fake lookup API and in-memory preferences.
Future<Widget> host(
  Widget child, {
  LookupApi? api,
  AppLanguage language = AppLanguage.en,
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues({'language': language.code});
  final prefs = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      if (api != null) lookupApiProvider.overrideWithValue(api),
      ...overrides,
    ],
    retry: (_, _) => null,
    child: Consumer(
      builder: (context, ref, _) => PsbcLocale(
        language: ref.watch(languageProvider),
        child: MaterialApp(theme: buildPsbcTheme(large: true), home: child),
      ),
    ),
  );
}

LookupApi apiReturning(int status, String body) =>
    LookupApi(ApiClient(baseUrl: 'http://test', httpClient: MockClient((_) async => http.Response(body, status))));

void main() {
  test('lookupProvider goes loading -> result, and resets to idle', () async {
    final container = ProviderContainer(
      overrides: [
        lookupApiProvider.overrideWithValue(
          apiReturning(
            200,
            '{"full_name":"Test Senior","osca_id":"X-1","barangay":"Mobod","age":70,"eligible":true,"eligibility_reason":"ELIGIBLE","payout":null}',
          ),
        ),
      ],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    expect(await container.read(lookupProvider.future), isNull);
    final pending = container.read(lookupProvider.notifier).lookup(oscaId: 'X-1', birthDate: '1950-01-01');
    expect(container.read(lookupProvider).isLoading, isTrue);
    await pending;
    expect(container.read(lookupProvider).value?.fullName, 'Test Senior');
    container.read(lookupProvider.notifier).reset();
    expect(container.read(lookupProvider).value, isNull);
  });

  test('lookupProvider exposes API errors', () async {
    final container = ProviderContainer(
      overrides: [lookupApiProvider.overrideWithValue(apiReturning(404, '{"error":"nf"}'))],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    await container.read(lookupProvider.notifier).lookup(oscaId: 'X-1', birthDate: '1950-01-01');
    final error = container.read(lookupProvider).error;
    expect(error, isA<ApiException>().having((e) => e.isNotFound, 'isNotFound', isTrue));
  });

  testWidgets('splash shows the logo, then opens the next screen after 2 seconds', (tester) async {
    await tester.pumpWidget(await host(const SplashScreen(next: Scaffold(body: Text('NEXT SCREEN')))));
    expect(find.text('PHILSENIOR'), findsOneWidget);
    // Logo and name are centred horizontally.
    final screenCenter = tester.view.physicalSize.width / tester.view.devicePixelRatio / 2;
    expect(tester.getCenter(find.text('PHILSENIOR')).dx, moreOrLessEquals(screenCenter, epsilon: 1));
    expect(tester.getCenter(find.byType(PsbcLogoMark)).dx, moreOrLessEquals(screenCenter, epsilon: 1));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('NEXT SCREEN'), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('NEXT SCREEN'), findsOneWidget);
    expect(find.text('PHILSENIOR'), findsNothing);
  });

  testWidgets('tapping the splash skips the animation', (tester) async {
    await tester.pumpWidget(await host(const SplashScreen(next: Scaffold(body: Text('NEXT SCREEN')))));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byType(SplashScreen));
    await tester.pumpAndSettle();
    expect(find.text('NEXT SCREEN'), findsOneWidget);
  });

  testWidgets('home asks for the OSCA ID before looking up', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await host(const HomeScreen(), api: apiReturning(500, '')));
    expect(find.text('Find your information'), findsOneWidget);
    await tester.ensureVisible(find.text('CHECK MY RECORD'));
    await tester.tap(find.text('CHECK MY RECORD'));
    await tester.pump();
    expect(find.textContaining('Please enter your OSCA ID'), findsOneWidget);
    // Then it asks for the birth date.
    await tester.enterText(find.byType(TextField), '10-00123');
    await tester.ensureVisible(find.text('CHECK MY RECORD'));
    await tester.tap(find.text('CHECK MY RECORD'));
    await tester.pump();
    expect(find.text('Please choose your birth date.'), findsOneWidget);
  });

  testWidgets('home shows a friendly not-found message', (tester) async {
    tester.view.physicalSize = const Size(1080, 3000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await host(const HomeScreen(), api: apiReturning(404, '{"error":"not found"}')));
    await tester.enterText(find.byType(TextField), 'OSCA-0000-001');
    // Birth date: one field that opens the calendar on the year list.
    await tester.ensureVisible(find.text('Select your birth date'));
    await tester.tap(find.text('Select your birth date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('${DateTime.now().year - 65}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('January 3, ${DateTime.now().year - 65}'), findsOneWidget);
    await tester.ensureVisible(find.text('CHECK MY RECORD'));
    await tester.tap(find.text('CHECK MY RECORD'));
    await tester.pumpAndSettle();
    expect(find.textContaining('We could not find a record'), findsOneWidget);
  });

  testWidgets('too many tries shows the wait time from the server', (tester) async {
    Future<String> messageFor(int seconds, AppLanguage language) async {
      late String text;
      await tester.pumpWidget(const SizedBox()); // fresh app, so the language applies
      await tester.pumpWidget(
        await host(
          Builder(
            builder: (context) {
              text = lookupErrorMessage(context, ApiException(429, 'x', retryAfter: Duration(seconds: seconds))).$1;
              return const SizedBox();
            },
          ),
          language: language,
        ),
      );
      return text;
    }

    expect(await messageFor(60, AppLanguage.en), contains('Please wait 1 minute,'));
    expect(await messageFor(290, AppLanguage.en), contains('Please wait 5 minutes,'));
    expect(await messageFor(3600, AppLanguage.en), contains('Please wait 1 hour,'));
    expect(await messageFor(300, AppLanguage.ceb), contains('paghulat og 5 ka minuto'));
  });

  test('ApiException reads retry_after_seconds from a 429 response', () async {
    final api = apiReturning(429, '{"error":"Too many tries","retry_after_seconds":300}');
    await expectLater(
      api.lookup(oscaId: 'X-1', birthDate: '1950-01-01'),
      throwsA(isA<ApiException>().having((e) => e.retryAfter, 'retryAfter', const Duration(minutes: 5))),
    );
  });

  testWidgets('result shows eligibility, payout and the representative card', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    addTearDown(tester.view.reset);
    final result = LookupResult({
      'full_name': 'Test Senior',
      'osca_id': 'OSCA-TEST-1',
      'barangay': 'Poblacion I',
      'age': 70,
      'eligible': true,
      'eligibility_reason': 'ELIGIBLE',
      'payout': {
        'date': '2026-12-07',
        'time': '09:00',
        'amount': '3000.00',
        'venue_name': 'Test Venue',
        'updated_at': '2026-11-27T00:00:00Z',
      },
    });
    await tester.pumpWidget(await host(ResultScreen(result: result)));
    expect(find.text('ELIGIBLE'), findsOneWidget);
    expect(find.text('Dec 7, 2026 (9:00 AM)'), findsOneWidget);
    expect(find.text('₱3,000.00'), findsOneWidget);
    expect(find.text('My representative'), findsOneWidget);
    expect(find.text('Request a representative'), findsOneWidget);
  });

  testWidgets('result without a published payout says so (in Bisaya)', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    addTearDown(tester.view.reset);
    final result = LookupResult({
      'full_name': 'Test Senior',
      'osca_id': 'X-1',
      'barangay': 'Mobod',
      'age': 70,
      'eligible': true,
      'eligibility_reason': 'ELIGIBLE',
      'payout': null,
    });
    await tester.pumpWidget(await host(ResultScreen(result: result), language: AppLanguage.ceb));
    expect(find.text('Wala pay sunod nga iskedyul sa payout'), findsOneWidget);
  });

  testWidgets('home opens the privacy notice', (tester) async {
    tester.view.physicalSize = const Size(1080, 3200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await host(const HomeScreen(), api: apiReturning(500, '')));
    await tester.ensureVisible(find.text('How we protect your data'));
    await tester.tap(find.text('How we protect your data'));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacyScreen), findsOneWidget);
    expect(find.text('Only you can see your record'), findsOneWidget);
    expect(find.textContaining('Data Privacy Act of 2012'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacyScreen), findsNothing);
  });

  testWidgets('privacy notice is shown in Bisaya', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await host(const PrivacyScreen(), language: AppLanguage.ceb));
    expect(find.text('Unsaon namo pagpanalipod sa imong datos'), findsOneWidget);
    expect(find.text('Ikaw ra ang makakita sa imong rekord'), findsOneWidget);
  });

  test('every privacy point is translated to Bisaya and Filipino', () {
    for (final (_, heading, text) in PrivacyScreen.points) {
      for (final key in [heading, text, 'How we protect your data']) {
        for (final language in [AppLanguage.ceb, AppLanguage.fil]) {
          expect(translate(language, key), isNot(key), reason: 'missing ${language.code}: $key');
        }
      }
    }
  });

  test('PayoutWatch notices changed and removed schedules, per senior', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final watch = PayoutWatch(prefs);
    LookupPayout payout(String date, {String venue = 'Barangay Hall'}) => LookupPayout({
      'date': date,
      'time': '09:00',
      'amount': '3000.00',
      'venue_name': venue,
      'updated_at': '2026-12-01T00:00:00Z',
    });

    expect(watch.check('OSCA-1', payout('2026-12-15')), PayoutChange.none); // first time
    expect(watch.check('osca-1 ', payout('2026-12-15')), PayoutChange.none); // same (ID normalised)
    expect(watch.check('OSCA-1', payout('2026-12-20')), PayoutChange.updated); // date moved
    expect(watch.check('OSCA-1', payout('2026-12-20', venue: 'City Gym')), PayoutChange.updated); // venue moved
    expect(watch.check('OSCA-1', null), PayoutChange.removed);
    expect(watch.check('OSCA-2', payout('2026-12-20')), PayoutChange.none); // another senior: first time

    // Only fingerprints are stored: no OSCA ID, venue or date text.
    final stored = prefs.getKeys().map((k) => '$k=${prefs.get(k)}').join(' ');
    for (final secret in ['OSCA', 'City Gym', '2026-12']) {
      expect(stored.contains(secret), isFalse, reason: 'stored "$secret": $stored');
    }
    // Known FNV-1a 32-bit test vectors.
    expect(PayoutWatch.fingerprint(''), '811c9dc5');
    expect(PayoutWatch.fingerprint('a'), 'e40c292c');
  });

  testWidgets('a changed payout schedule shows the "updated" notice', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    addTearDown(tester.view.reset);
    var date = '2026-12-15';
    final api = LookupApi(
      ApiClient(
        baseUrl: 'http://test',
        httpClient: MockClient(
          (_) async => http.Response(
            '{"full_name":"Test Senior","osca_id":"OSCA-1","barangay":"Mobod","age":70,"eligible":true,'
            '"eligibility_reason":"ELIGIBLE","payout":{"date":"$date","time":"09:00","amount":"3000.00",'
            '"venue_name":"Barangay Hall","updated_at":"2026-12-01T00:00:00Z"}}',
            200,
          ),
        ),
      ),
    );
    await tester.pumpWidget(await host(const HomeScreen(), api: api));

    Future<void> checkRecord() async {
      await tester.enterText(find.byType(TextField), 'OSCA-1');
      if (find.text('Select your birth date').evaluate().isNotEmpty) {
        await tester.ensureVisible(find.text('Select your birth date'));
        await tester.tap(find.text('Select your birth date'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('${DateTime.now().year - 65}'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('3'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.text('CHECK MY RECORD'));
      await tester.tap(find.text('CHECK MY RECORD'));
      await tester.pumpAndSettle();
    }

    await checkRecord(); // first time: no notice
    expect(find.text('Test Senior'), findsOneWidget);
    expect(find.text('Your payout schedule was updated'), findsNothing);
    Navigator.of(tester.element(find.text('Test Senior'))).pop();
    await tester.pumpAndSettle();

    date = '2026-12-22'; // OSCA moves the payout
    await checkRecord();
    expect(find.text('Your payout schedule was updated'), findsOneWidget);
    Navigator.of(tester.element(find.text('Test Senior'))).pop();
    await tester.pumpAndSettle();

    await checkRecord(); // same schedule again: notice gone
    expect(find.text('Your payout schedule was updated'), findsNothing);
  });
}
