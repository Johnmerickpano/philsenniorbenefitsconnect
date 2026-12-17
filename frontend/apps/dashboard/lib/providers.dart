// Application state for the OSCA dashboard (Riverpod).
//
//   core       apiProvider (the dashboard is English only)
//   session    authProvider (signed-in staff member), routerProvider
//   reference  metaProvider, openFlagsProvider
//   data       one provider per screen; `family` providers are keyed by filters
//
// After any change, call `ref.refreshData()` to reload every data provider.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:psbc_api/psbc_api.dart';

/// API base URL, set at build time:
///   flutter run -d chrome --dart-define-from-file=config/dev.json
/// "same-origin" means the API is served from the dashboard's own address (the
/// hosted dashboard forwards /api to the backend), so login cookies stay first-party.
const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://localhost:8080');

String get _resolvedApiBaseUrl => apiBaseUrl == 'same-origin' ? Uri.base.origin : apiBaseUrl;

// ---------------------------------------------------------------- core

/// The API client. Browser requests carry the CSRF header; an expired session
/// signs the user out (handled by [AuthNotifier.expire]).
final apiProvider = Provider<PsbcApi>((ref) {
  final api = PsbcApi(ApiClient(baseUrl: _resolvedApiBaseUrl));
  api.client.defaultHeaders = const {'X-PSBC-Client': 'dashboard'};
  api.client.onSessionExpired = () => ref.read(authProvider.notifier).expire();
  return api;
});

// ---------------------------------------------------------------- session

@immutable
class AuthState {
  const AuthState({this.profile, this.notice});

  /// Null when signed out.
  final Profile? profile;

  /// Message for the sign-in page (e.g. "Your session has ended").
  final String? notice;

  bool get signedIn => profile != null;
  bool get isAdmin => profile?.isAdmin ?? false;
}

class AuthNotifier extends AsyncNotifier<AuthState> {
  PsbcApi get _api => ref.read(apiProvider);

  /// Restores an existing session from the httpOnly cookie.
  @override
  Future<AuthState> build() async {
    try {
      return AuthState(profile: await _api.me());
    } catch (_) {
      return const AuthState();
    }
  }

  /// Throws [ApiException] on failure (the form shows the message).
  Future<void> signIn(String identifier, String password, {required bool remember}) async {
    final profile = await _api.login(identifier, password, remember: remember);
    state = AsyncData(AuthState(profile: profile));
    ref.refreshData();
  }

  void passwordChanged(Profile profile) {
    state = AsyncData(AuthState(profile: profile));
    ref.refreshData();
  }

  Future<void> signOut() async {
    try {
      await _api.logout();
    } catch (_) {}
    state = const AsyncData(AuthState());
  }

  void expire() {
    if (state.value?.signedIn != true) return;
    state = const AsyncData(AuthState(notice: 'Your session has ended. Please sign in again.'));
  }
}

final authProvider = AsyncNotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

/// Signed-in profile (null while signed out or restoring).
final profileProvider = Provider<Profile?>((ref) => ref.watch(authProvider).value?.profile);

// ---------------------------------------------------------------- reference data

/// Barangays, statuses and the current quarter.
final metaProvider = FutureProvider<Meta>((ref) => ref.watch(apiProvider).meta());

/// Open review items (sidebar badge, bell dot).
final openFlagsProvider = FutureProvider<int>((ref) => ref.watch(apiProvider).openFlagCount());

// ---------------------------------------------------------------- screen data

final summaryProvider = FutureProvider<DashboardSummary>((ref) => ref.watch(apiProvider).summary());

typedef RecordsQuery = ({String status, String? barangay, int page, int pageSize, String search});

/// One page of beneficiary records, or global-search matches when `search` has 2+ characters.
final recordsProvider = FutureProvider.family<Paged<RecordRow>, RecordsQuery>((ref, q) async {
  final api = ref.watch(apiProvider);
  if (q.search.length >= 2) {
    final hits = await api.search(q.search);
    final rows = hits
        .where((h) => h['kind'] == 'RECORD')
        .map((h) => RecordRow({...h, 'record_status': h['record_status'] ?? ''}))
        .toList();
    return Paged(rows, page: 1, totalPages: 1, total: rows.length);
  }
  return api.records(status: q.status, barangay: q.barangay, page: q.page, pageSize: q.pageSize);
});

final recordDetailProvider = FutureProvider.autoDispose.family<RecordDetail, String>(
  (ref, id) => ref.watch(apiProvider).record(id),
);

typedef FlagsQuery = ({String? type, int? limit});

final flagsProvider = FutureProvider.family<(List<ReviewFlag>, int), FlagsQuery>(
  (ref, q) => ref.watch(apiProvider).flags(type: q.type, limit: q.limit),
);

typedef ProxiesQuery = ({String status, int page, int pageSize});

final proxiesProvider = FutureProvider.family<Paged<ProxyEntry>, ProxiesQuery>(
  (ref, q) => ref.watch(apiProvider).proxies(status: q.status, page: q.page, pageSize: q.pageSize),
);

/// Restricted, audit-logged on the server: auto-disposed so every opening is a fresh (logged) view.
final proxyDetailsProvider = FutureProvider.autoDispose.family<ProxyEntry, (String, String)>(
  (ref, ids) => ref.watch(apiProvider).proxyDetails(ids.$1, ids.$2),
);

/// Online representative requests: status tab plus filters.
typedef ProxyRequestsQuery = ({
  String status,
  String? barangay,
  String? condition,
  String? source,
  bool? homeVisit,
  String? from,
  String? to,
  String q,
  int page,
});

final proxyRequestsProvider = FutureProvider.family<Paged<ProxyRequest>, ProxyRequestsQuery>(
  (ref, q) => ref
      .watch(apiProvider)
      .proxyRequests(
        status: q.status,
        barangay: q.barangay,
        condition: q.condition,
        source: q.source,
        homeVisit: q.homeVisit,
        from: q.from,
        to: q.to,
        q: q.q.isEmpty ? null : q.q,
        page: q.page,
        pageSize: 20,
      ),
);

/// Requests per status (sidebar badge, overview card).
/// Refreshes with the bell, so new requests from the app show up without a reload.
final proxyRequestCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  if (ref.watch(profileProvider) == null) return const {};
  final timer = Timer(notificationPollInterval, ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return ref.watch(apiProvider).proxyRequestCounts();
});

/// Restricted, audit-logged on the server: auto-disposed so every opening is a fresh (logged) view.
final proxyRequestDetailProvider = FutureProvider.autoDispose.family<ProxyRequestDetail, String>(
  (ref, id) => ref.watch(apiProvider).proxyRequest(id),
);

final schedulesProvider = FutureProvider.family<List<Schedule>, String>(
  (ref, quarter) => ref.watch(apiProvider).schedules(quarter),
);

final scheduleClaimsProvider = FutureProvider.autoDispose.family<Map<String, int>, String>(
  (ref, id) async => (await ref.watch(apiProvider).schedule(id)).$2,
);

final batchJobsProvider = FutureProvider.family<List<BatchJob>, int>(
  (ref, limit) => ref.watch(apiProvider).batchJobs(limit: limit),
);

final staffProvider = FutureProvider<List<StaffMember>>((ref) => ref.watch(apiProvider).staff());

final settingsProvider = FutureProvider<Json>((ref) => ref.watch(apiProvider).settings());

/// Security incident reports and how many are not reviewed yet (administrators only;
/// other accounts get an empty list without calling the API).
final securityReportsProvider = FutureProvider<(List<SecurityReport>, int)>((ref) async {
  if (!(ref.watch(profileProvider)?.isAdmin ?? false)) return (const <SecurityReport>[], 0);
  return ref.watch(apiProvider).securityReports();
});

/// How often the notification bell checks for new items while signed in.
const notificationPollInterval = Duration(seconds: 60);

/// The notification bell: review queue, published payouts and (administrators
/// only, decided by the server) security reports. Refreshes itself every minute.
final notificationsProvider = FutureProvider<NotificationList>((ref) async {
  if (ref.watch(profileProvider) == null) return NotificationList(const {});
  final timer = Timer(notificationPollInterval, ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return ref.watch(apiProvider).notifications();
});

/// Last full backup / restore (administrators only).
final backupStatusProvider = FutureProvider<BackupStatus>((ref) => ref.watch(apiProvider).backupStatus());

/// Audit log of one day (YYYY-MM-DD) with "load more".
class AuditState {
  const AuditState(this.entries, this.cursor);
  final List<AuditEntry> entries;
  final String cursor;
  bool get hasMore => cursor.isNotEmpty;
}

class AuditNotifier extends AsyncNotifier<AuditState> {
  AuditNotifier(this.day);
  final String day;

  @override
  Future<AuditState> build() async {
    final (entries, next) = await ref.watch(apiProvider).audit(day);
    return AuditState(entries, next);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore) return;
    final (entries, next) = await ref.read(apiProvider).audit(day, cursor: current.cursor);
    state = AsyncData(AuditState([...current.entries, ...entries], next));
  }
}

final auditProvider = AsyncNotifierProvider.family<AuditNotifier, AuditState, String>(AuditNotifier.new);

// ---------------------------------------------------------------- refresh

void _refreshData(void Function(ProviderOrFamily) invalidate) {
  for (final p in <ProviderOrFamily>[
    summaryProvider,
    recordsProvider,
    recordDetailProvider,
    flagsProvider,
    openFlagsProvider,
    proxiesProvider,
    proxyRequestsProvider,
    proxyRequestCountsProvider,
    schedulesProvider,
    batchJobsProvider,
    staffProvider,
    settingsProvider,
    securityReportsProvider,
    notificationsProvider,
    backupStatusProvider,
    metaProvider,
    auditProvider,
  ]) {
    invalidate(p);
  }
}

extension RefreshDataRef on Ref {
  /// Reload every screen's data after a change (or sign-in).
  void refreshData() => _refreshData(invalidate);
}

extension RefreshDataWidgetRef on WidgetRef {
  /// Reload every screen's data after a change.
  void refreshData() => _refreshData(invalidate);
}

/// Public city-wide totals for the sign-in page (null when disabled or unreachable).
final loginStatsProvider = FutureProvider.autoDispose<Map<String, int>?>((ref) => ref.watch(apiProvider).loginStats());
