import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_dashboard/pages/profile_page.dart';
import 'package:psbc_dashboard/providers.dart';
import 'package:psbc_dashboard/widgets/change_password_dialog.dart';
import 'package:psbc_ui/psbc_ui.dart';

Map<String, dynamic> _profileFor({required bool admin}) => {
  'user_id': 'u1',
  'full_name': 'Test Officer',
  'first_name': 'Test',
  'staff_id': 'OSCA-0001',
  'email': 'officer@example.test',
  'role': admin ? 'OSCA_ADMIN' : 'OSCA_STAFF',
  'role_label': admin ? 'Administrator' : 'Records Officer',
  'is_admin': admin,
  'must_change_password': false,
  'last_login_at': '2026-12-01T01:05:00Z',
  'created_at': '2026-11-20T00:00:00Z',
};

Future<void> pumpProfile(WidgetTester tester, {required bool admin, List<Map<String, dynamic>>? changeRequests}) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final profile = _profileFor(admin: admin);
  final api = PsbcApi(ApiClient(
    baseUrl: 'http://test',
    httpClient: MockClient((r) async {
      if (r.url.path.endsWith('/auth/change-password')) {
        changeRequests?.add(jsonDecode(r.body) as Map<String, dynamic>);
        return http.Response(jsonEncode(profile), 200);
      }
      if (r.url.path.endsWith('/auth/me')) return http.Response(jsonEncode(profile), 200);
      return http.Response('{}', 200);
    }),
  ));
  final container = ProviderContainer(overrides: [apiProvider.overrideWithValue(api)], retry: (_, _) => null);
  addTearDown(container.dispose);
  await container.read(authProvider.future);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(theme: buildPsbcTheme(), home: const Scaffold(body: SingleChildScrollView(child: ProfilePage()))),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Records Officers see their account but cannot change the password', (tester) async {
    await pumpProfile(tester, admin: false);
    expect(find.text('OSCA-0001'), findsOneWidget);
    expect(find.text('Records Officer'), findsWidgets);
    expect(find.text('Only an administrator can change your password'), findsOneWidget);
    expect(find.text('Save new password'), findsNothing);
    expect(find.byType(EditableText), findsNothing);
    expect(find.textContaining('Report a security concern'), findsOneWidget); // officers can report
  });

  testWidgets('administrators see the account and are pointed to Staff Access for the password', (tester) async {
    await pumpProfile(tester, admin: true);
    expect(find.text('My profile'), findsOneWidget);
    expect(find.text('Your OSCA administrator account.'), findsOneWidget);
    expect(find.text('OSCA-0001'), findsOneWidget);
    expect(find.text('officer@example.test'), findsOneWidget);
    expect(find.text('Administrator'), findsWidgets);
    expect(find.text('Nov 20, 2026'), findsOneWidget); // account created
    expect(find.textContaining('Report a security concern'), findsNothing); // admins receive reports
    // No password form here any more: it lives in Staff Access > Manage on the admin's own row.
    expect(find.byType(EditableText), findsNothing);
    expect(find.text('Change your password in Staff Access'), findsOneWidget);
    expect(find.text('Go to Staff Access'), findsOneWidget);
  });

  testWidgets('"Change my password" dialog validates and sends the change', (tester) async {
    final changeRequests = <Map<String, dynamic>>[];
    await pumpProfile(tester, admin: true, changeRequests: changeRequests);
    showChangeOwnPasswordDialog(tester.element(find.byType(ProfilePage)));
    await tester.pumpAndSettle();
    expect(find.text('Change my password'), findsOneWidget);

    // Mismatched new passwords are caught before calling the server.
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'Old-password-1');
    await tester.enterText(fields.at(1), 'New-password-22');
    await tester.enterText(fields.at(2), 'Different-pass-33');
    await tester.tap(find.text('Save new password'));
    await tester.pumpAndSettle();
    expect(find.text('The new passwords do not match.'), findsOneWidget);
    expect(changeRequests, isEmpty);

    // A valid change is sent and the dialog closes.
    await tester.enterText(fields.at(2), 'New-password-22');
    await tester.tap(find.text('Save new password'));
    await tester.pumpAndSettle();
    expect(changeRequests, [
      {'current_password': 'Old-password-1', 'new_password': 'New-password-22'},
    ]);
    expect(find.text('Change my password'), findsNothing);
  });
}
