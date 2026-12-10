import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_ui/psbc_ui.dart';

import 'pages/audit_page.dart';
import 'pages/batch_page.dart';
import 'pages/change_password_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/login_page.dart';
import 'pages/payouts_page.dart';
import 'pages/profile_page.dart';
import 'pages/proxy_page.dart';
import 'pages/records_page.dart';
import 'pages/review_page.dart';
import 'pages/security_page.dart';
import 'pages/settings_page.dart';
import 'pages/staff_page.dart';
import 'providers.dart';
import 'shell/shell.dart';
import 'ui.dart';
import 'web_files.dart';
import 'widgets/proxy_panel.dart' show printPage;

void main() {
  printPage = printHtml;
  runApp(
    ProviderScope(
      // Screens show errors with a "Try again" button; don't retry API calls automatically.
      retry: (_, _) => null,
      child: const DashboardApp(),
    ),
  );
}

/// The navigator inside the signed-in shell (sidebar + top bar).
final shellNavigatorKey = GlobalKey<NavigatorState>();

/// Routes that only administrators may open (also enforced by the API).
const adminRoutes = {'/audit', '/staff', '/settings', '/security'};

/// The router re-evaluates its redirect whenever the sign-in state changes.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  Page<void> page(Widget child) => NoTransitionPage(child: child);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final path = state.matchedLocation;
      if (!auth.hasValue) return path == '/loading' ? null : '/loading';
      final profile = auth.value!.profile;
      if (profile == null) return path == '/login' ? null : '/login';
      if (profile.mustChangePassword) return path == '/change-password' ? null : '/change-password';
      if (path == '/login' || path == '/loading' || path == '/change-password') return '/';
      if (adminRoutes.contains(path) && !profile.isAdmin) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/loading', builder: (_, _) => const _Loading()),
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(path: '/change-password', builder: (_, _) => const ChangePasswordPage()),
      ShellRoute(
        navigatorKey: shellNavigatorKey,
        builder: (context, state, child) =>
            AppShell(location: state.matchedLocation, navigatorKey: shellNavigatorKey, child: child),
        routes: [
          GoRoute(path: '/', pageBuilder: (_, _) => page(const DashboardPage())),
          GoRoute(path: '/records', pageBuilder: (_, _) => page(const RecordsPage())),
          GoRoute(path: '/review', pageBuilder: (_, _) => page(const ReviewPage())),
          GoRoute(
            path: '/proxies',
            pageBuilder: (_, state) =>
                page(ProxyPage(tab: state.uri.queryParameters['tab'], openId: state.uri.queryParameters['id'])),
          ),
          // Older links (the bell, bookmarks) open the requests tab.
          GoRoute(
            path: '/proxy-requests',
            redirect: (_, state) {
              final id = state.uri.queryParameters['id'];
              return '/proxies?tab=requests${id == null ? '' : '&id=$id'}';
            },
          ),
          GoRoute(path: '/batch', pageBuilder: (_, _) => page(const BatchPage())),
          GoRoute(path: '/payouts', pageBuilder: (_, _) => page(const PayoutsPage())),
          GoRoute(path: '/audit', pageBuilder: (_, _) => page(const AuditPage())),
          GoRoute(path: '/staff', pageBuilder: (_, _) => page(const StaffPage())),
          GoRoute(path: '/settings', pageBuilder: (_, _) => page(const SettingsPage())),
          GoRoute(path: '/security', pageBuilder: (_, _) => page(const SecurityPage())),
          GoRoute(path: '/profile', pageBuilder: (_, _) => page(const ProfilePage())),
        ],
      ),
    ],
  );
});

class DashboardApp extends ConsumerWidget {
  const DashboardApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PsbcLocale(
    // The OSCA dashboard is English only (no language switcher).
    language: AppLanguage.en,
    child: MaterialApp.router(
      scaffoldMessengerKey: messengerKey,
      title: 'PhilSenior Benefits Connect · OSCA Admin',
      debugShowCheckedModeBanner: false,
      theme: buildPsbcTheme(),
      routerConfig: ref.watch(routerProvider),
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PsbcWordmark(),
          SizedBox(height: 24),
          SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
        ],
      ),
    ),
  );
}
