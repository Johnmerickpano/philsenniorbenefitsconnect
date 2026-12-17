import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_dashboard/providers.dart';
import 'package:psbc_dashboard/ui.dart';
import 'package:psbc_dashboard/widgets/proxy_claim_stub.dart';
import 'package:psbc_dashboard/widgets/proxy_panel.dart';
import 'package:psbc_ui/psbc_ui.dart';

Map<String, dynamic> profile({required bool admin}) => {
  'user_id': 'u1',
  'full_name': admin ? 'Ada Head' : 'Sam Staff',
  'staff_id': 'OSCA-0001',
  'role': admin ? 'OSCA_ADMIN' : 'OSCA_STAFF',
  'role_label': admin ? 'OSCA Head' : 'Administrative Staff',
  'is_admin': admin,
  'must_change_password': false,
};

/// A representative verified online: every paper original still missing.
Map<String, dynamic> awaitingHardcopy() => {
  'beneficiary_id': 'b1',
  'rep_id': 'r1',
  'beneficiary_name': 'Lola Rosa Cruz',
  'osca_id': 'OSCA-2026-0001',
  'barangay_name': 'Lahug',
  'beneficiary_condition': 'BEDRIDDEN',
  'home_visit': true,
  'rep_name': 'Carla Cruz',
  'relationship': 'DAUGHTER',
  'id_masked': '••••6789',
  'id_type': 'UMID',
  'rep_mobile': '09171234567',
  'doc_letter': 'MISSING',
  'doc_id': 'MISSING',
  'doc_med': 'MISSING',
  'doc_osca_id': 'MISSING',
  'doc_relationship': 'MISSING',
  'doc_life': 'VERIFIED',
  'doc_photo': 'MISSING',
  'doc_body_photo': 'MISSING',
  'doc_barangay': 'NOT_REQUIRED',
  'verification_status': 'INCOMPLETE',
  'stage': 'AWAITING_DOCUMENTS',
  'source': 'APP',
  'auth_status': 'PENDING',
  'valid_from': '2026-12-01',
  'valid_until': null,
  'validity': '',
  'reference_no': 'PRX-2026-00002',
  'online_accepted': ['doc_med', 'doc_letter'],
  'visit_status': '',
  'visit_notes': '',
};

Map<String, dynamic> active() => {
  ...awaitingHardcopy(),
  for (final k in ['doc_letter', 'doc_id', 'doc_med', 'doc_osca_id', 'doc_relationship', 'doc_photo', 'doc_body_photo'])
    k: 'VERIFIED',
  'verification_status': 'VERIFIED',
  'stage': 'ACTIVE',
  'auth_status': 'VERIFIED',
  'verified_at': '2026-12-01T02:00:00Z',
  'valid_until': '2026-12-20',
  'validity': 'EXPIRING_SOON',
  'visit_status': 'VISITED',
  'visited_on': '2026-12-02',
  'visit_validated_by_name': 'Sam Staff',
  'visit_notes': 'Seen in bed.',
};

void main() {
  late List<String> calls;
  late Map<String, dynamic> patched;
  late List<String> printed;

  http.Response json(Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Future<void> open(WidgetTester tester, Map<String, dynamic> rep, {bool admin = false}) async {
    tester.view.physicalSize = const Size(1400, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = PsbcApi(
      ApiClient(
        baseUrl: 'http://test',
        httpClient: MockClient((r) async {
          final path = r.url.path;
          calls.add('${r.method} $path');
          if (path == '/api/v1/auth/me') return json(profile(admin: admin));
          if (path == '/api/v1/proxies/b1/r1/print') {
            return json({'representative': rep, 'printed_at': '2026-12-11T03:00:00Z', 'printed_by': 'Ada Head'});
          }
          if (path == '/api/v1/proxies/b1/r1') {
            if (r.method == 'PATCH') patched = (jsonDecode(r.body) as Map).cast();
            return json(rep);
          }
          return http.Response('{}', 200);
        }),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiProvider.overrideWithValue(api)],
        retry: (_, _) => null,
        child: MaterialApp(
          theme: buildPsbcTheme(),
          scaffoldMessengerKey: messengerKey,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                ref.watch(authProvider);
                return TextButton(
                  onPressed: () => showProxyDetails(context, ProxyEntry(rep)),
                  child: const Text('open'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    calls = [];
    patched = {};
    printed = [];
    printPage = printed.add;
  });

  testWidgets('online request: awaiting hardcopy, digital copies marked, no claim stub yet', (tester) async {
    await open(tester, awaitingHardcopy());
    expect(find.text('Awaiting hardcopy'), findsOneWidget);
    expect(find.text('Verified online, awaiting the paper originals'), findsOneWidget);
    expect(find.text('Digital copy verified online — awaiting physical original at OSCA office'), findsNWidgets(2));
    expect(find.text('PRX-2026-00002'), findsOneWidget);
    // The old proof-of-life item is done, so it is hidden.
    expect(find.text('Proof of life (old checklist)'), findsNothing);
    expect(find.byKey(const Key('print-claim-stub')), findsNothing);
    // Staff see the automatic date, not a field.
    expect(find.text('Valid until (OSCA Head may change)'), findsNothing);
    expect(find.textContaining('verified date + 90 days'), findsOneWidget);
  });

  testWidgets('home visit: recording a visit fills the date and the staff name', (tester) async {
    await open(tester, awaitingHardcopy());
    expect(find.byKey(const Key('home-visit-section')), findsOneWidget);
    await tester.ensureVisible(find.text('Visited and confirmed'));
    await tester.tap(find.text('Visited and confirmed'));
    await tester.pumpAndSettle();
    expect(find.text('Sam Staff'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(FormText, 'What was seen during the visit'),
        matching: find.byType(TextField),
      ),
      'Seen in bed.',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(patched['visit_status'], 'VISITED');
    expect(patched['visited_on'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    expect(patched['visit_notes'], 'Seen in bed.');
    expect(patched.containsKey('valid_until'), isFalse);
  });

  testWidgets('home visit section is hidden when not bedridden and no visit is needed', (tester) async {
    await open(tester, {...awaitingHardcopy(), 'beneficiary_condition': 'MOBILITY_IMPAIRED', 'home_visit': false});
    expect(find.byKey(const Key('home-visit-section')), findsNothing);
  });

  testWidgets('an open old proof-of-life item is still shown', (tester) async {
    await open(tester, {...awaitingHardcopy(), 'doc_life': 'MISSING'});
    expect(find.text('Proof of life (old checklist)'), findsOneWidget);
  });

  testWidgets('active: OSCA Head can change valid until, sees the expiry badge and prints the stub', (tester) async {
    await open(tester, active(), admin: true);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Expiring soon'), findsOneWidget);
    expect(find.text('Digital copy verified online'), findsNWidgets(2));
    final field = find.descendant(
      of: find.widgetWithText(FormText, 'Valid until (OSCA Head may change)'),
      matching: find.byType(TextField),
    );
    expect(field, findsOneWidget);
    await tester.enterText(field, '2027-03-31');

    await tester.tap(find.byKey(const Key('print-claim-stub')));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/v1/proxies/b1/r1/print'));
    expect(printed, hasLength(1));
    expect(printed.single, contains('PRX-2026-00002'));

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(patched['valid_until'], '2027-03-31');
    // The visit was not changed, so it is not resent (keeps who validated it).
    expect(patched.containsKey('visit_status'), isFalse);
  });

  test('claim stub: reference, masked IDs, the 8 requirements, escaped text', () {
    final html = claimStubHtml(
      ProxyClaimStub({
        'representative': {...active(), 'rep_name': '<b>Carla</b>'},
        'printed_at': '2026-12-11T03:00:00Z',
        'printed_by': 'Ada Head',
      }),
      condition: 'Bedridden',
      relationship: 'Daughter',
    );
    expect(html, contains('PRX-2026-00002'));
    expect(html, contains('••••6789'));
    expect(html, contains('•••• 4567'));
    expect(html, isNot(contains('09171234567')));
    expect(html, contains('&lt;b&gt;Carla&lt;/b&gt;'));
    expect('<tr><td class="num">'.allMatches(html), hasLength(8));
    expect(html, contains('Ada Head'));
    expect(html, contains('Visited and confirmed'));
  });
}
