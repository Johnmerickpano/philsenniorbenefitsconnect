import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_ui/psbc_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'providers.dart';
import 'splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    // A failed lookup is shown to the user; never retry it automatically.
    retry: (_, _) => null,
    child: const SeniorApp(),
  ));
}

class SeniorApp extends ConsumerWidget {
  const SeniorApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PsbcLocale(
        language: ref.watch(languageProvider),
        child: MaterialApp(
          title: 'PhilSenior Benefits Connect',
          debugShowCheckedModeBanner: false,
          theme: buildPsbcTheme(large: true),
          // Respect the phone's text size, but keep layouts usable.
          builder: (context, child) {
            final media = MediaQuery.of(context);
            final scale = media.textScaler.scale(1).clamp(1.0, 1.4);
            return MediaQuery(data: media.copyWith(textScaler: TextScaler.linear(scale)), child: child!);
          },
          // 5-second logo animation, then the lookup screen.
          home: const SplashScreen(),
        ),
      );
}
