import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:psbc_mobile/account_screens.dart';
import 'package:psbc_mobile/services/api_service.dart';
import 'package:psbc_ui/psbc_ui.dart';

Widget host(Widget child) => PsbcLocale(
  language: AppLanguage.en,
  child: MaterialApp(theme: buildPsbcTheme(large: true), home: child),
);

/// In-memory stand-in for the phone's secure storage plugin.
final Map<String, String> secure = {};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    secure.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async {
        final args = (call.arguments as Map).cast<String, Object?>();
        final key = args['key'] as String?;
        switch (call.method) {
          case 'write':
            secure[key!] = args['value'] as String;
          case 'read':
            return secure[key];
          case 'delete':
            secure.remove(key);
          case 'containsKey':
            return secure.containsKey(key);
        }
        return null;
      },
    );
  });

  testWidgets('register checks the 8-character password before calling the server', (tester) async {
    var called = false;
    ApiService.client = MockClient((_) async {
      called = true;
      return http.Response('{}', 201);
    });
    await tester.pumpWidget(host(const RegisterScreen()));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Juan Dela Cruz');
    await tester.enterText(fields.at(1), 'juan@example.com');
    await tester.enterText(fields.at(2), 'short');
    await tester.enterText(fields.at(3), 'short');
    await tester.ensureVisible(find.text('CREATE ACCOUNT'));
    await tester.tap(find.text('CREATE ACCOUNT'));
    await tester.pump();
    expect(find.text('The password must have at least 8 characters.'), findsOneWidget);
    expect(called, isFalse);
  });

  testWidgets('sign in saves the token and opens the profile', (tester) async {
    ApiService.client = MockClient((request) async {
      if (request.url.path == '/api/login') {
        return http.Response(jsonEncode({'message': 'Login successful', 'token': 'tok123'}), 200);
      }
      expect(request.headers['Authorization'], 'Bearer tok123');
      return http.Response(jsonEncode({'fullname': 'Juan Dela Cruz', 'email': 'juan@example.com'}), 200);
    });
    await tester.pumpWidget(host(const LoginScreen()));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'juan@example.com');
    await tester.enterText(fields.at(1), 'password123');
    await tester.tap(find.text('SIGN IN'));
    await tester.pumpAndSettle();
    expect(secure.values, contains('tok123'));
    expect(find.text('Juan Dela Cruz'), findsOneWidget);
  });

  testWidgets('wrong password shows a message', (tester) async {
    ApiService.client = MockClient((_) async => http.Response(jsonEncode({'message': 'Invalid credentials'}), 401));
    await tester.pumpWidget(host(const LoginScreen()));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'juan@example.com');
    await tester.enterText(fields.at(1), 'wrongpass');
    await tester.tap(find.text('SIGN IN'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong email or password.'), findsOneWidget);
    expect(secure, isEmpty);
  });
}
