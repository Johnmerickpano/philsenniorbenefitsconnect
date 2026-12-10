import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_mobile/providers.dart';
import 'package:psbc_mobile/proxy_documents.dart';
import 'package:psbc_mobile/proxy_screens.dart';
import 'package:psbc_mobile/proxy_watch.dart';
import 'package:psbc_ui/psbc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_test.dart' show host;

const SeniorLogin login = (oscaId: 'X-1', birthDate: '1950-01-01');

SeniorProxy proxy(Map<String, Object?> json) => SeniorProxy(json.cast<String, dynamic>());

void main() {
  group('ProxyWatch', () {
    late ProxyWatch watch;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      watch = ProxyWatch(await SharedPreferences.getInstance());
    });

    test('first check and unchanged state give no notice', () {
      expect(watch.check('X-1', proxy({'request_status': 'FOR_REVIEW'})), isNull);
      expect(watch.check('X-1', proxy({'request_status': 'FOR_REVIEW'})), isNull);
      expect(watch.notices('X-1'), isEmpty);
    });

    test('a status change gives a notice and is listed newest first', () {
      watch.check('X-1', proxy({'request_status': 'FOR_REVIEW'}));
      final n1 = watch.check('X-1', proxy({'request_status': 'INCOMPLETE'}));
      expect(n1?.code, 'REQ:INCOMPLETE');
      final n2 = watch.check('X-1', proxy({'request_status': 'VERIFIED', 'stage': 'AWAITING_DOCUMENTS'}));
      expect(n2?.code, 'STAGE:AWAITING_DOCUMENTS');
      expect(watch.notices('x-1 ').map((n) => n.code), ['STAGE:AWAITING_DOCUMENTS', 'REQ:INCOMPLETE']);
    });

    test('a change made on this phone is not announced', () {
      watch.check('X-1', null);
      watch.remember('X-1', 'REQ:FOR_REVIEW');
      expect(watch.check('X-1', proxy({'request_status': 'FOR_REVIEW'})), isNull);
    });

    test('stores no name or ID, only fingerprints and codes', () async {
      watch.check('X-1', proxy({'request_status': 'FOR_REVIEW', 'rep_name': 'Juan Dela Cruz'}));
      watch.check('X-1', proxy({'request_status': 'DENIED', 'rep_name': 'Juan Dela Cruz'}));
      final prefs = await SharedPreferences.getInstance();
      final dump = prefs.getKeys().map((k) => '$k=${prefs.get(k)}').join(';');
      expect(dump, isNot(contains('Juan')));
      expect(dump, isNot(contains('X-1')));
    });
  });

  test('every proxy notice and status label is translated', () {
    final codes = [
      'REQ:FOR_REVIEW',
      'REQ:INCOMPLETE',
      'REQ:DENIED',
      'STAGE:AWAITING_DOCUMENTS',
      'STAGE:DOCUMENTS_CHECKING',
      'STAGE:ACTIVE',
      'STAGE:REVOKED',
    ];
    for (final code in codes) {
      final n = ProxyNotice(code, DateTime(2026));
      for (final text in [n.title, n.message, statusLook(code).$1]) {
        for (final lang in [AppLanguage.ceb, AppLanguage.fil]) {
          expect(translate(lang, text), isNot(text), reason: '"$text" has no ${lang.code} text');
        }
      }
    }
  });

  test('OSCA''s 8 requirements are in Bisaya and Filipino', () {
    expect(requirements, hasLength(8));
    expect(requirements.where((r) => !r.required).map((r) => r.key), ['doc_barangay']);
    for (final r in requirements) {
      // Some titles stay in English in OSCA's list (e.g. "Authorization Letter"); every description is translated.
      expect(translate(AppLanguage.ceb, r.text), isNot(r.text), reason: '"${r.text}" has no Bisaya text');
      expect(translate(AppLanguage.fil, r.text), isNot(r.text), reason: '"${r.text}" has no Filipino text');
    }
    // OSCA's own Bisaya wording.
    expect(
      translate(AppLanguage.ceb, requirements[2].text),
      'Bag-ong litrato nga nagpakita nga naghigda o naa sa katre ang senior citizen (i-print sa bond paper).',
    );
  });

  testWidgets('card without a representative opens the intro, and the form checks each step', (tester) async {
    await tester.pumpWidget(
      await host(
        Scaffold(
          body: SingleChildScrollView(
            child: RepresentativeCard(login: login, initial: proxy({'can_submit': true})),
          ),
        ),
      ),
    );
    expect(find.text('My representative'), findsOneWidget);
    await tester.tap(find.text('Request a representative'));
    await tester.pumpAndSettle();
    expect(find.text('Who can be your representative'), findsOneWidget);
    await tester.ensureVisible(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 4'), findsOneWidget);
    // Next without choosing a condition shows the error and stays on step 1.
    await tester.ensureVisible(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text("Choose the senior's condition."), findsOneWidget);
    expect(find.text('Step 1 of 4'), findsOneWidget);
    await tester.ensureVisible(find.text('Bedridden'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bedridden'));
    await tester.ensureVisible(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 4'), findsOneWidget);
    expect(find.text('Only the last 4 characters are kept.'), findsOneWidget);
  });

  testWidgets('step 4 needs every required document, then sends the request and the files', (tester) async {
    tester.view.physicalSize = const Size(1080, 9000);
    addTearDown(tester.view.reset);
    Map<String, dynamic>? sent;
    final uploads = <String>[];
    final api = LookupApi(
      ApiClient(
        baseUrl: 'http://test',
        httpClient: MockClient((req) async {
          if (req.url.path.endsWith('/files')) {
            final body = utf8.decode(req.bodyBytes, allowMalformed: true);
            uploads.add(RegExp(r'name="doc_key"\r\n\r\n(\w+)').firstMatch(body)!.group(1)!);
            return http.Response(
              '{"file_id":"f${uploads.length}","doc_key":"x","review":"UPLOADED"}',
              201,
              headers: {'content-type': 'application/json'},
            );
          }
          sent = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            '{"reference_no":"PRX-2026-00001","status":"FOR_REVIEW"}',
            201,
            headers: {'content-type': 'application/json'},
          );
        }),
      ),
    );
    await tester.pumpWidget(
      await host(
        const ProxyFormScreen(login: login),
        api: api,
        overrides: [documentPickerProvider.overrideWithValue(const FakePicker())],
      ),
    );
    await tester.tap(find.text('Bedridden'));
    await tester.ensureVisible(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Full name of the representative'), 'Maria Santos');
    await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Relationship to the senior'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daughter').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, "Representative's mobile number"), '09171234567');
    await tester.tap(find.widgetWithText(DropdownButtonFormField<String>, "Representative's valid ID"));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Passport').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'ID number'), 'P1234567A');
    await tester.ensureVisible(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('Step 3 of 4'), findsOneWidget);
    expect(find.text('Passport ···· 567A'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 4 opens with OSCA's official list.
    expect(find.text('Official requirements (Bedridden Representative)'), findsOneWidget);
    expect(find.text('Whole-body picture of the senior citizen'), findsWidgets);
    await tester.tap(find.text('OK, I understand'));
    await tester.pumpAndSettle();
    expect(find.text('Step 4 of 4'), findsOneWidget);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();

    // Sending with nothing attached is refused.
    await tester.ensureVisible(find.text('Send request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send request'));
    await tester.pumpAndSettle();
    expect(find.text('Please add this document.'), findsNWidgets(7));
    expect(sent, isNull);

    // One photo for each of the 7 required documents (the barangay certification is optional).
    for (var i = 0; i < 7; i++) {
      await tester.ensureVisible(find.text('Take photo').at(i));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take photo').at(i));
      await tester.pumpAndSettle();
    }
    expect(find.text('Please add this document.'), findsNothing);
    await tester.ensureVisible(find.text('Send request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send request'));
    await tester.pumpAndSettle();

    expect(sent?['relationship'], 'DAUGHTER');
    expect(sent?['osca_id'], 'X-1');
    expect(sent?['confirmed'], true);
    expect(uploads, ['doc_med', 'doc_letter', 'doc_body_photo', 'doc_photo', 'doc_osca_id', 'doc_id', 'doc_relationship']);
    expect(find.text('PRX-2026-00001'), findsOneWidget);
    expect(find.text('Your request was sent'), findsOneWidget);
  });

  testWidgets('status screen shows the staff note, fix button and timeline', (tester) async {
    final api = LookupApi(
      ApiClient(
        baseUrl: 'http://test',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'proxy': {'request_status': 'INCOMPLETE', 'reference_no': 'PRX-2026-00002', 'source': 'APP'},
              'request': {
                'reference_no': 'PRX-2026-00002',
                'status': 'INCOMPLETE',
                'source': 'APP',
                'rep_name': 'Maria Santos',
                'relationship': 'DAUGHTER',
                'staff_note': 'The ID photo is blurred.',
                'files': [
                  {'file_id': 'f1', 'doc_key': 'doc_med', 'file_name': 'med.jpg', 'review': 'ACCEPTED'},
                  {'file_id': 'f2', 'doc_key': 'doc_id', 'file_name': 'id.jpg', 'review': 'REJECTED', 'review_note': 'Too dark'},
                ],
                'id_type': 'Passport',
                'id_number_last4': '567A',
                'timeline': [
                  {'event_type': 'SUBMITTED', 'at': '2026-12-01T01:00:00Z'},
                  {'event_type': 'MARKED_INCOMPLETE', 'at': '2026-12-02T01:00:00Z', 'note': 'The ID photo is blurred.'},
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      ),
    );
    await tester.pumpWidget(await host(const ProxyStatusScreen(login: login), api: api));
    await tester.pumpAndSettle();
    expect(find.text('Needs a fix'), findsOneWidget);
    expect(find.text('The ID photo is blurred.'), findsWidgets);
    expect(find.text('Fix and send again'), findsOneWidget);
    expect(find.text('OSCA asked for a fix'), findsOneWidget);
    expect(find.text('Request sent'), findsOneWidget);
    expect(find.text('Documents you sent'), findsOneWidget);
    expect(find.text('Too dark'), findsOneWidget);
    expect(find.text('Accepted by OSCA'), findsOneWidget);
  });
}

/// Returns a tiny JPEG instead of opening the camera or the files.
class FakePicker extends DocumentPicker {
  const FakePicker();

  @override
  Future<PickedDoc?> takePhoto() async => PickedDoc('photo.jpg', Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2]));

  @override
  Future<PickedDoc?> chooseFile() async => PickedDoc('scan.pdf', Uint8List.fromList('%PDF-1.7'.codeUnits));
}
