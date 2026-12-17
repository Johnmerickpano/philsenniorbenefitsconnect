import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_dashboard/providers.dart';
import 'package:psbc_dashboard/ui.dart';
import 'package:psbc_dashboard/widgets/backup_section.dart';
import 'package:psbc_ui/psbc_ui.dart';

const _profile = {
  'user_id': 'u1',
  'full_name': 'Ada Admin',
  'staff_id': 'OSCA-0001',
  'role': 'OSCA_ADMIN',
  'role_label': 'OSCA Head',
  'is_admin': true,
  'must_change_password': false,
};

void main() {
  late List<String> calls;
  late String restoreBody;
  Map<String, dynamic>? lastBackup;

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = PsbcApi(ApiClient(
      baseUrl: 'http://test',
      httpClient: MockClient((r) async {
        final path = r.url.path;
        calls.add('${r.method} $path');
        switch (path) {
          case '/api/v1/auth/me':
            return http.Response(jsonEncode(_profile), 200);
          case '/api/v1/backup/status':
            return http.Response(jsonEncode({'last_backup': lastBackup, 'last_restore': null}), 200);
          case '/api/v1/dashboard/summary':
            return http.Response(jsonEncode({'last_backup': lastBackup}), 200);
          case '/api/v1/backup/export':
            return http.Response.bytes([1, 2, 3], 200, headers: {
              'content-disposition': 'attachment; filename="PSBC-backup-2026-12-08-0900.xlsx"',
            });
          case '/api/v1/backup/restore':
            restoreBody = latin1.decode(r.bodyBytes);
            return http.Response(jsonEncode({
              'inserted': 12,
              'already_present': 340,
              'skipped_conflict': 1,
              'invalid': 0,
              'backup_created_at': '2026-12-01T01:00:00.000Z',
            }), 200);
        }
        return http.Response('{}', 200);
      }),
    ));
    await tester.pumpWidget(ProviderScope(
      overrides: [apiProvider.overrideWithValue(api)],
      retry: (_, _) => null,
      child: MaterialApp(
        theme: buildPsbcTheme(),
        scaffoldMessengerKey: messengerKey,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() {
    calls = [];
    restoreBody = '';
    lastBackup = null;
  });

  testWidgets('export downloads the backup file', (tester) async {
    final saved = <DownloadedFile>[];
    await pump(tester, BackupSection(pickFile: () async => null, saveFile: saved.add));
    expect(find.text('No backup has been made yet'), findsOneWidget);

    await tester.tap(find.text('Export full backup'));
    await tester.pumpAndSettle();
    expect(saved.single.name, 'PSBC-backup-2026-12-08-0900.xlsx');
    expect(calls, contains('GET /api/v1/backup/export'));
  });

  testWidgets('restore needs RESTORE typed and reports what was added', (tester) async {
    await pump(
      tester,
      BackupSection(
        pickFile: () async => (name: 'PSBC-backup.xlsx', bytes: Uint8List.fromList([80, 75, 3, 4])),
        saveFile: (_) {},
      ),
    );
    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    expect(find.text('Restore from backup?'), findsOneWidget);

    final restoreButton = find.widgetWithText(FilledButton, 'Restore');
    expect(tester.widget<FilledButton>(restoreButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'restore');
    await tester.pump();
    expect(tester.widget<FilledButton>(restoreButton).onPressed, isNull, reason: 'must match exactly');
    await tester.enterText(find.byType(TextField), 'RESTORE');
    await tester.pump();
    await tester.tap(restoreButton);
    await tester.pumpAndSettle();

    expect(calls, contains('POST /api/v1/backup/restore'));
    expect(restoreBody, contains('name="confirm"'));
    expect(restoreBody, contains('RESTORE'));
    expect(find.text('Restore finished'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('340'), findsOneWidget);
  });

  testWidgets('cancelling the confirmation sends nothing', (tester) async {
    await pump(
      tester,
      BackupSection(
        pickFile: () async => (name: 'PSBC-backup.xlsx', bytes: Uint8List.fromList([1])),
        saveFile: (_) {},
      ),
    );
    await tester.tap(find.text('Restore from backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('POST /api/v1/backup/restore')));
  });

  testWidgets('dashboard note warns when there is no recent backup', (tester) async {
    await pump(tester, LastBackupNote(onOpenSettings: () {}, now: DateTime.utc(2026, 12, 8)));
    expect(find.text('Last backup: none yet'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
  });

  testWidgets('dashboard note shows a recent backup', (tester) async {
    lastBackup = {'at': '2026-12-07T01:30:00Z', 'by_name': 'Ada Admin', 'tables': 47, 'rows': 900};
    await pump(tester, LastBackupNote(onOpenSettings: () {}, now: DateTime.utc(2026, 12, 8)));
    expect(find.textContaining('Last backup: Dec 7, 2026'), findsOneWidget);
    expect(find.textContaining('by Ada Admin'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
  });
}
