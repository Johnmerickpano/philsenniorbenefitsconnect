import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_dashboard/pages/login_page.dart';
import 'package:psbc_dashboard/providers.dart';
import 'package:psbc_ui/psbc_ui.dart';

void main() {
  testWidgets('after several wrong passwords the password field can still be typed in', (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = PsbcApi(ApiClient(
      baseUrl: 'http://test',
      httpClient: MockClient((r) async => r.url.path.endsWith('/login')
          ? http.Response('{"error":"Incorrect staff ID, email or password."}', 401)
          : http.Response('{"error":"not signed in"}', 401)),
    ));
    await tester.pumpWidget(ProviderScope(
      overrides: [apiProvider.overrideWithValue(api)],
      retry: (_, _) => null,
      child: MaterialApp(theme: buildPsbcTheme(), home: const LoginPage()),
    ));
    await tester.pumpAndSettle();

    final fields = find.byType(EditableText);
    await tester.enterText(fields.first, 'OSCA-0001');
    await tester.enterText(fields.last, 'wrong-password');

    for (var attempt = 1; attempt <= 3; attempt++) {
      await tester.showKeyboard(fields.last);
      await tester.testTextInput.receiveAction(TextInputAction.done); // press Enter in the password field
      await tester.pumpAndSettle();
      expect(find.text('Incorrect staff ID, email or password.'), findsOneWidget);

      final password = tester.widget<EditableText>(fields.last);
      expect(password.readOnly, isFalse, reason: 'attempt $attempt: field must accept typing again');
      expect(password.focusNode.hasFocus, isTrue, reason: 'attempt $attempt: cursor returns to the password');
      expect(password.controller.selection, const TextSelection(baseOffset: 0, extentOffset: 14));
    }
  });
}
