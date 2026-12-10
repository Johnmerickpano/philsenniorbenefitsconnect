import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_dashboard/providers.dart';

const _profile = {
  'user_id': 'u1',
  'full_name': 'Test Officer',
  'first_name': 'Test',
  'staff_id': 'OSCA-0001',
  'role': 'OSCA_STAFF',
  'role_label': 'Administrative Staff',
  'is_admin': false,
  'must_change_password': false,
};

Future<ProviderContainer> containerWith(http.Response Function(http.Request) handler) async {
  final api = PsbcApi(ApiClient(baseUrl: 'http://test', httpClient: MockClient((r) async => handler(r))));
  final container = ProviderContainer(overrides: [
    apiProvider.overrideWithValue(api),
  ], retry: (_, _) => null);
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('no session cookie: signed out', () async {
    final c = await containerWith((_) => http.Response('{"error":"auth"}', 401));
    final auth = await c.read(authProvider.future);
    expect(auth.signedIn, isFalse);
    expect(c.read(profileProvider), isNull);
  });

  test('restores an existing session, then signs out and expires', () async {
    final c = await containerWith((r) => r.url.path.endsWith('/me')
        ? http.Response(jsonEncode(_profile), 200)
        : http.Response('', 204));
    expect((await c.read(authProvider.future)).profile?.staffId, 'OSCA-0001');
    expect(c.read(profileProvider)?.roleLabel, 'Administrative Staff');

    c.read(authProvider.notifier).expire();
    expect(c.read(authProvider).value?.signedIn, isFalse);
    expect(c.read(authProvider).value?.notice, contains('session has ended'));
  });

  test('sign-in sends remember and stores the profile', () async {
    Map<String, dynamic>? body;
    final c = await containerWith((r) {
      if (r.url.path.endsWith('/login')) {
        body = jsonDecode(r.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'user': _profile}), 200);
      }
      return http.Response('{"error":"auth"}', 401);
    });
    await c.read(authProvider.future);
    await c.read(authProvider.notifier).signIn('OSCA-0001', 'secret-password', remember: true);
    expect(body?['remember'], isTrue);
    expect(c.read(profileProvider)?.firstName, 'Test');
  });

  test('failed sign-in throws the API message and stays signed out', () async {
    final c = await containerWith((_) => http.Response('{"error":"Incorrect staff ID, email or password."}', 401));
    await c.read(authProvider.future);
    expect(
      () => c.read(authProvider.notifier).signIn('x', 'y', remember: false),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('Incorrect'))),
    );
    expect(c.read(profileProvider), isNull);
  });

  test('records query with 2+ characters uses global search', () async {
    final c = await containerWith((r) => r.url.path.endsWith('/search')
        ? http.Response(jsonEncode({'data': [{'kind': 'RECORD', 'beneficiary_id': 'b1', 'display_name': 'Aquino, T.'}]}), 200)
        : http.Response('{"error":"unexpected"}', 500));
    final page = await c.read(recordsProvider((status: '', barangay: null, page: 1, pageSize: 7, search: 'aq')).future);
    expect(page.items.single.displayName, 'Aquino, T.');
  });
}
