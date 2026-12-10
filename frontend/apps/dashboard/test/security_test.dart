import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_dashboard/pages/security_page.dart';
import 'package:psbc_dashboard/providers.dart';
import 'package:psbc_dashboard/widgets/security_report_dialog.dart';
import 'package:psbc_ui/psbc_ui.dart';

Map<String, dynamic> profile({required bool admin}) => {
  'user_id': 'u1',
  'full_name': admin ? 'Ada Admin' : 'Rhea Officer',
  'staff_id': admin ? 'OSCA-0001' : 'OSCA-0002',
  'role': admin ? 'OSCA_ADMIN' : 'OSCA_STAFF',
  'role_label': admin ? 'OSCA Head' : 'Administrative Staff',
  'is_admin': admin,
  'must_change_password': false,
};

Future<ProviderContainer> signedIn(WidgetTester tester, bool admin, http.Response Function(http.Request) handler) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final api = PsbcApi(ApiClient(
    baseUrl: 'http://test',
    httpClient: MockClient((r) async =>
        r.url.path.endsWith('/auth/me') ? http.Response(jsonEncode(profile(admin: admin)), 200) : handler(r)),
  ));
  final container = ProviderContainer(overrides: [apiProvider.overrideWithValue(api)], retry: (_, _) => null);
  addTearDown(container.dispose);
  await container.read(authProvider.future);
  return container;
}

void main() {
  testWidgets('staff can report a security concern', (tester) async {
    final sent = <Map<String, dynamic>>[];
    final container = await signedIn(tester, false, (r) {
      if (r.method == 'POST' && r.url.path == '/api/v1/security/reports') {
        sent.add(jsonDecode(r.body) as Map<String, dynamic>);
        return http.Response('{"report_id":"r1"}', 201);
      }
      return http.Response('{}', 200);
    });
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildPsbcTheme(),
        home: Scaffold(
          body: Builder(builder: (context) => TextButton(onPressed: () => showSecurityReportDialog(context), child: const Text('open'))),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Report a security concern'), findsOneWidget);

    // Nothing filled in: both fields are flagged and nothing is sent.
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(find.text('Choose what happened.'), findsOneWidget);
    expect(find.text('Describe what happened (at least 10 characters).'), findsOneWidget);
    expect(sent, isEmpty);

    // Choose a category, describe it, send.
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suspicious sign-in or someone used my account').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Someone signed in to my account at 2 AM.');
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(sent, [
      {'category': 'SUSPICIOUS_LOGIN', 'description': 'Someone signed in to my account at 2 AM.'},
    ]);
    expect(find.text('Report a security concern'), findsNothing); // dialog closed
  });

  testWidgets('administrators see reports and mark them reviewed', (tester) async {
    var reviewed = false;
    final reviewCalls = <String>[];
    final container = await signedIn(tester, true, (r) {
      if (r.method == 'POST' && r.url.path.endsWith('/review')) {
        reviewCalls.add(r.url.path);
        reviewed = true;
        return http.Response('', 204);
      }
      if (r.url.path == '/api/v1/security/reports') {
        return http.Response(
          jsonEncode({
            'open': reviewed ? 0 : 1,
            'items': [
              {
                'report_id': 'r1',
                'category': 'WRONG_DATA_CHANGE',
                'category_label': 'A record was changed and I did not do it',
                'description': 'Status of OSCA-2026-00002 changed overnight.',
                'reporter_name': 'Rhea Officer',
                'reporter_staff_id': 'OSCA-0002',
                'reported_at': '2026-12-01T02:00:00Z',
                'reviewed': reviewed,
                if (reviewed) 'reviewed_by': 'Ada Admin',
                if (reviewed) 'reviewed_at': '2026-12-01T03:00:00Z',
              },
            ],
          }),
          200,
        );
      }
      return http.Response('{}', 200);
    });
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: buildPsbcTheme(), home: const Scaffold(body: SingleChildScrollView(child: SecurityPage()))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('A record was changed and I did not do it'), findsOneWidget);
    expect(find.text('1 new'), findsOneWidget);
    expect(find.textContaining('Reported by Rhea Officer (OSCA-0002)'), findsOneWidget);

    await tester.tap(find.text('Mark as reviewed'));
    await tester.pumpAndSettle();
    expect(reviewCalls, ['/api/v1/security/reports/r1/review']);
    expect(find.text('Mark as reviewed'), findsNothing);
    expect(find.text('Reviewed'), findsOneWidget);
    expect(find.textContaining('Reviewed by Ada Admin'), findsOneWidget);
  });
}
