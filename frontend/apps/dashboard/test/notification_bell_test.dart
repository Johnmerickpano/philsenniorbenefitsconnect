import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_dashboard/providers.dart';
import 'package:psbc_dashboard/widgets/notification_bell.dart';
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

Map<String, dynamic> _item(String key, String kind, String title, String link, {bool read = false}) => {
  'key': key,
  'kind': kind,
  'title': title,
  'body': 'Details for $key',
  'at': '2026-12-08T01:00:00Z',
  'link': link,
  'read': read,
};

void main() {
  late Set<String> readKeys;
  late List<String> calls;

  Map<String, dynamic> listBody() {
    final items = [
      _item('security:r1', 'SECURITY', 'Security report to review', '/security'),
      _item('review:f1', 'REVIEW', 'Possible duplicate to review', '/review'),
      _item('payout:p1', 'PAYOUT', 'Payout schedule published', '/payouts'),
    ].map((i) => {...i, 'read': readKeys.contains(i['key'])}).toList();
    return {'items': items, 'unread': items.where((i) => i['read'] != true).length, 'total': items.length};
  }

  Future<void> pumpBell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = PsbcApi(ApiClient(
      baseUrl: 'http://test',
      httpClient: MockClient((r) async {
        final path = r.url.path;
        if (path.endsWith('/auth/me')) return http.Response(jsonEncode(_profile), 200);
        if (path == '/api/v1/notifications') return http.Response(jsonEncode(listBody()), 200);
        calls.add('${r.method} $path ${r.body}');
        if (path == '/api/v1/notifications/read') {
          readKeys.addAll(((jsonDecode(r.body) as Map)['keys'] as List).cast<String>());
          return http.Response('', 204);
        }
        if (path == '/api/v1/notifications/read-all') {
          readKeys.addAll(['security:r1', 'review:f1', 'payout:p1']);
          return http.Response('{"marked":3}', 200);
        }
        return http.Response('{}', 200);
      }),
    ));
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Align(alignment: Alignment.topRight, child: NotificationBell())),
      ),
      GoRoute(path: '/security', builder: (_, _) => const Scaffold(body: Text('SECURITY PAGE'))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [apiProvider.overrideWithValue(api)],
      retry: (_, _) => null,
      child: MaterialApp.router(theme: buildPsbcTheme(), routerConfig: router),
    ));
    await tester.pumpAndSettle();
  }

  setUp(() {
    readKeys = {};
    calls = [];
  });

  testWidgets('badge shows unread count and the dropdown lists every source', (tester) async {
    await pumpBell(tester);
    expect(find.text('3'), findsOneWidget); // unread badge

    await tester.tap(find.byIcon(Icons.notifications_none_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('3 unread'), findsOneWidget);
    expect(find.text('Security report to review'), findsOneWidget);
    expect(find.text('Possible duplicate to review'), findsOneWidget);
    expect(find.text('Payout schedule published'), findsOneWidget);
  });

  testWidgets('mark as read and mark all as read', (tester) async {
    await pumpBell(tester);
    await tester.tap(find.byIcon(Icons.notifications_none_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Mark as read').first);
    await tester.pumpAndSettle();
    expect(calls.single, contains('/api/v1/notifications/read {"keys":["security:r1"]}'));
    expect(find.text('2 unread'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.text('Mark all as read'));
    await tester.pumpAndSettle();
    expect(calls.last, startsWith('POST /api/v1/notifications/read-all'));
    expect(find.textContaining('unread'), findsNothing);
    expect(find.byTooltip('Mark as read'), findsNothing);
  });

  testWidgets('opening an item marks it read and goes to its page', (tester) async {
    await pumpBell(tester);
    await tester.tap(find.byIcon(Icons.notifications_none_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Security report to review'));
    await tester.pumpAndSettle();
    expect(find.text('SECURITY PAGE'), findsOneWidget);
    expect(readKeys, {'security:r1'});
  });
}
