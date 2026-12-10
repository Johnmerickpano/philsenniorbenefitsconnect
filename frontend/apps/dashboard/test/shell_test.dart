import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_dashboard/providers.dart';
import 'package:psbc_dashboard/shell/shell.dart';
import 'package:psbc_ui/psbc_ui.dart';

void main() {
  testWidgets('a menu left open is closed when the page changes', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final shellKey = GlobalKey<NavigatorState>();
    final router = GoRouter(initialLocation: '/staff', routes: [
      ShellRoute(
        navigatorKey: shellKey,
        builder: (context, state, child) =>
            AppShell(location: state.matchedLocation, navigatorKey: shellKey, child: child),
        routes: [
          GoRoute(
            path: '/staff',
            pageBuilder: (_, _) => NoTransitionPage(
              child: Builder(
                builder: (context) => TextButton(
                  // Opened on the shell's own navigator, like a dropdown inside a page.
                  onPressed: () => showMenu<String>(
                    context: context,
                    position: const RelativeRect.fromLTRB(400, 200, 0, 0),
                    items: const [PopupMenuItem(value: 'delete', child: Text('Delete account'))],
                  ),
                  child: const Text('Manage'),
                ),
              ),
            ),
          ),
          GoRoute(path: '/records', pageBuilder: (_, _) => const NoTransitionPage(child: Text('RECORDS PAGE'))),
        ],
      ),
    ]);
    addTearDown(router.dispose);
    final api = PsbcApi(ApiClient(
      baseUrl: 'http://test',
      httpClient: MockClient((_) async => http.Response('{"error":"auth"}', 401)),
    ));
    await tester.pumpWidget(ProviderScope(
      overrides: [apiProvider.overrideWithValue(api)],
      retry: (_, _) => null,
      child: MaterialApp.router(theme: buildPsbcTheme(), routerConfig: router),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();
    expect(find.text('Delete account'), findsOneWidget);

    router.go('/records'); // e.g. a sidebar click while the menu is open
    await tester.pumpAndSettle();
    expect(find.text('RECORDS PAGE'), findsOneWidget);
    expect(find.text('Delete account'), findsNothing);
  });
}
