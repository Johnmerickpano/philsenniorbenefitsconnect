import 'dart:typed_data';

import 'client.dart';
import 'models.dart';

/// Typed endpoints used by the OSCA dashboard.
class PsbcApi {
  PsbcApi(this.client);
  final ApiClient client;

  // --- Session ---
  Future<Profile> login(String identifier, String password, {bool remember = false}) async {
    final json = await client.post('/api/v1/auth/login', {
      'username': identifier,
      'password': password,
      'remember': remember,
    });
    return Profile((json['user'] as Map).cast<String, dynamic>());
  }

  /// Public city-wide totals for the sign-in page (null when disabled).
  Future<Map<String, int>?> loginStats() async {
    try {
      return countsOf(await client.get('/api/v1/public/login-stats'));
    } on ApiException {
      return null;
    }
  }

  Future<Profile> me() async => Profile((await client.get('/api/v1/auth/me') as Map).cast<String, dynamic>());

  Future<void> logout() => client.post('/api/v1/auth/logout');

  Future<Profile> changePassword(String current, String next) async => Profile(
    (await client.post('/api/v1/auth/change-password', {'current_password': current, 'new_password': next}) as Map)
        .cast<String, dynamic>(),
  );

  // --- Reference & dashboard ---
  Future<Meta> meta() async => Meta((await client.get('/api/v1/meta') as Map).cast<String, dynamic>());

  Future<DashboardSummary> summary() async =>
      DashboardSummary((await client.get('/api/v1/dashboard/summary') as Map).cast<String, dynamic>());

  Future<List<Json>> search(String q) async => listOf((await client.get('/api/v1/search', {'q': q}))['data']);

  // --- Records ---
  Future<Paged<RecordRow>> records({String? status, String? barangay, int page = 1, int pageSize = 25}) async {
    final json = await client.get('/api/v1/registry', {
      'status': status,
      'barangay': barangay,
      'page': page,
      'page_size': pageSize,
    });
    return Paged(
      listOf(json['data']).map(RecordRow.new).toList(),
      page: intOf(json['page']),
      totalPages: intOf(json['total_pages']),
      total: intOf(json['total']),
      counts: countsOf(json['counts']),
    );
  }

  Future<RecordDetail> record(String id) async =>
      RecordDetail((await client.get('/api/v1/registry/$id') as Map).cast<String, dynamic>());

  Future<Json> createRecord(Json form) async => (await client.post('/api/v1/registry', form) as Map).cast();

  Future<Json> updateRecord(String id, Json form) async =>
      (await client.put('/api/v1/registry/$id', form) as Map).cast();

  /// Returns {applied, queued, flag_id?}.
  Future<Json> changeStatus(String id, String status, {String remarks = '', String reportedBy = ''}) async =>
      (await client.post('/api/v1/beneficiaries/$id/status', {
        'status': status,
        'remarks': remarks,
        'reported_by': reportedBy,
      }) as Map).cast();

  // --- Review queue ---
  Future<(List<ReviewFlag>, int)> flags({String? type, int? limit}) async {
    final json = await client.get('/api/v1/review/flags', {'type': type, 'limit': limit});
    return (listOf(json['data']).map(ReviewFlag.new).toList(), intOf(json['total']));
  }

  Future<int> openFlagCount() async => intOf((await client.get('/api/v1/review/counts'))['total']);

  Future<ReviewFlag> decide(String flagId, String action, {String? keepId, String remarks = ''}) async => ReviewFlag(
    (await client.post('/api/v1/review/flags/$flagId/decision', {
      'action': action,
      'keep_beneficiary_id': keepId,
      'remarks': remarks,
    }) as Map).cast(),
  );

  Future<ReviewFlag> setEvidence(String flagId, Map<String, String> evidence) async =>
      ReviewFlag((await client.patch('/api/v1/review/flags/$flagId/evidence', {'evidence': evidence}) as Map).cast());

  Future<ReviewFlag> holdPayout(String flagId, bool hold) async =>
      ReviewFlag((await client.post('/api/v1/review/flags/$flagId/hold-payout', {'hold': hold}) as Map).cast());

  // --- Proxy registry ---
  Future<Paged<ProxyEntry>> proxies({String? status, int page = 1, int pageSize = 25}) async {
    final json = await client.get('/api/v1/proxies', {'status': status, 'page': page, 'page_size': pageSize});
    return Paged(
      listOf(json['data']).map(ProxyEntry.new).toList(),
      page: intOf(json['page']),
      totalPages: intOf(json['total_pages']),
      total: intOf(json['total']),
      counts: countsOf(json['counts']),
    );
  }

  /// Restricted: audit-logged on the server.
  Future<ProxyEntry> proxyDetails(String beneficiaryId, String repId) async =>
      ProxyEntry((await client.get('/api/v1/proxies/$beneficiaryId/$repId') as Map).cast());

  Future<Json> registerProxy(Json form) async => (await client.post('/api/v1/proxies', form) as Map).cast();

  /// Active (not revoked) representatives of a beneficiary, the maximum allowed,
  /// and the senior's open online request (the walk-in form links to it).
  Future<ProxyCapacity> proxyCapacity(String beneficiaryId) async =>
      ProxyCapacity((await client.get('/api/v1/proxies/capacity', {'beneficiary_id': beneficiaryId}) as Map).cast());

  Future<ProxyEntry> updateProxy(String beneficiaryId, String repId, Json changes) async =>
      ProxyEntry((await client.patch('/api/v1/proxies/$beneficiaryId/$repId', changes) as Map).cast());

  /// Records the claim-stub print in the audit log and returns what to print
  /// (an Active representative only).
  Future<ProxyClaimStub> printProxyStub(String beneficiaryId, String repId) async =>
      ProxyClaimStub((await client.post('/api/v1/proxies/$beneficiaryId/$repId/print') as Map).cast());

  // --- Online representative requests (from the senior app) ---
  Future<Paged<ProxyRequest>> proxyRequests({
    String status = 'FOR_REVIEW',
    String? barangay,
    String? condition,
    String? source,
    bool? homeVisit,
    String? from,
    String? to,
    String? q,
    int page = 1,
    int pageSize = 25,
  }) async {
    final json = await client.get('/api/v1/proxy-requests', {
      'status': status,
      'barangay': barangay,
      'condition': condition,
      'source': source,
      'home_visit': homeVisit?.toString(),
      'from': from,
      'to': to,
      'q': q,
      'page': page,
      'page_size': pageSize,
    });
    return Paged(
      listOf(json['data']).map(ProxyRequest.new).toList(),
      page: intOf(json['page']),
      totalPages: intOf(json['total_pages']),
      total: intOf(json['total']),
      counts: countsOf(json['counts']),
    );
  }

  Future<Map<String, int>> proxyRequestCounts() async => countsOf(await client.get('/api/v1/proxy-requests/counts'));

  /// Restricted: shows the mobile number; audit-logged on the server.
  Future<ProxyRequestDetail> proxyRequest(String id) async =>
      ProxyRequestDetail((await client.get('/api/v1/proxy-requests/$id') as Map).cast());

  /// decision: VERIFIED | INCOMPLETE | DENIED (a note is required for the last two).
  Future<ProxyRequest> decideProxyRequest(String id, String decision, {String note = ''}) async => ProxyRequest(
    ((await client.post('/api/v1/proxy-requests/$id/decision', {'decision': decision, 'note': note}))['request'] as Map)
        .cast(),
  );

  /// One uploaded document of a request (staff only; every view is audit-logged).
  Future<DownloadedFile> proxyRequestFile(String id, String fileId) =>
      client.download('/api/v1/proxy-requests/$id/files/$fileId');

  /// Accept a file, or reject it with a note the senior will read.
  Future<ProxyFile> reviewProxyRequestFile(String id, String fileId, String review, {String note = ''}) async =>
      ProxyFile(
        (await client.post('/api/v1/proxy-requests/$id/files/$fileId/review', {'review': review, 'note': note}) as Map)
            .cast(),
      );

  // --- Payout schedules ---
  Future<List<Schedule>> schedules(String quarter) async =>
      listOf((await client.get('/api/v1/payouts', {'quarter': quarter}))['data']).map(Schedule.new).toList();

  Future<(Schedule, Map<String, int>)> schedule(String id) async {
    final json = await client.get('/api/v1/payouts/$id');
    return (Schedule((json['schedule'] as Map).cast()), countsOf(json['claims']));
  }

  Future<Schedule> createSchedule(Json form) async =>
      Schedule((await client.post('/api/v1/payouts', form) as Map).cast());
  Future<Schedule> updateSchedule(String id, Json form) async =>
      Schedule((await client.put('/api/v1/payouts/$id', form) as Map).cast());
  Future<Schedule> publishSchedule(String id) async =>
      Schedule((await client.post('/api/v1/payouts/$id/publish') as Map).cast());
  Future<Schedule> cancelSchedule(String id) async =>
      Schedule((await client.post('/api/v1/payouts/$id/cancel') as Map).cast());
  Future<Map<String, int>> recordClaim(String id, String oscaId, String method) async =>
      countsOf((await client.post('/api/v1/payouts/$id/claims', {'osca_id': oscaId, 'method': method}))['claims']);

  // --- Excel batch & reports ---
  Future<(BatchJob, List<ImportRow>)> uploadMasterlist(String fileName, Uint8List bytes) async {
    final json = await client.upload('/api/v1/imports', 'file', fileName, bytes);
    return (BatchJob((json['job'] as Map).cast()), listOf(json['problems']).map(ImportRow.new).toList());
  }

  Future<(BatchJob, List<ImportRow>, int)> importBatch(String id, {String? status, int page = 1}) async {
    final json = await client.get('/api/v1/imports/$id', {'status': status, 'page': page});
    return (
      BatchJob((json['job'] as Map).cast()),
      listOf(json['rows']).map(ImportRow.new).toList(),
      intOf(json['total_pages']),
    );
  }

  Future<BatchJob> confirmImport(String id, {required bool includeDuplicates}) async => BatchJob(
    ((await client.post('/api/v1/imports/$id/confirm', {'include_duplicates': includeDuplicates}))['job'] as Map)
        .cast(),
  );

  Future<void> cancelImport(String id) => client.post('/api/v1/imports/$id/cancel');

  Future<List<BatchJob>> batchJobs({int limit = 10}) async =>
      listOf((await client.get('/api/v1/batch-jobs', {'limit': limit}))['data']).map(BatchJob.new).toList();

  Future<DownloadedFile> export(String type, {String? quarter, String? status}) =>
      client.download('/api/v1/exports/$type', {'quarter': quarter, 'status': status});

  Future<DownloadedFile> importTemplate() => client.download('/api/v1/imports/template');

  // --- Administration ---
  Future<(List<AuditEntry>, String)> audit(String date, {String? cursor}) async {
    final json = await client.get('/api/v1/audit', {'date': date, 'cursor': cursor, 'page_size': 50});
    return (listOf(json['data']).map(AuditEntry.new).toList(), json['next_cursor'] as String? ?? '');
  }

  Future<List<StaffMember>> staff() async =>
      listOf((await client.get('/api/v1/staff'))['data']).map(StaffMember.new).toList();
  Future<StaffMember> createStaff(Json form) async =>
      StaffMember((await client.post('/api/v1/staff', form) as Map).cast());
  Future<StaffMember> updateStaff(String id, Json changes) async =>
      StaffMember((await client.patch('/api/v1/staff/$id', changes) as Map).cast());

  /// Permanently deletes an account created by mistake. The server refuses
  /// (409) when the account has recorded work; deactivate those instead.
  Future<void> deleteStaff(String id) => client.delete('/api/v1/staff/$id');
  Future<void> resetStaffPassword(String id, String temporaryPassword) =>
      client.post('/api/v1/staff/$id/reset-password', {'temporary_password': temporaryPassword});

  // --- Security incident reports ---
  /// Any staff member: report a security concern.
  Future<void> reportSecurityConcern(String category, String description) async =>
      client.post('/api/v1/security/reports', {'category': category, 'description': description});

  /// Administrators: all reports, newest first, and how many are not reviewed yet.
  Future<(List<SecurityReport>, int)> securityReports() async {
    final json = (await client.get('/api/v1/security/reports') as Map).cast<String, dynamic>();
    final items = [for (final e in json['items'] as List? ?? []) SecurityReport((e as Map).cast<String, dynamic>())];
    return (items, intOf(json['open']));
  }

  Future<void> reviewSecurityReport(String id) async => client.post('/api/v1/security/reports/$id/review');

  // --- Notification bell ---
  /// Review queue, published payouts and (administrators only, decided by the
  /// server) security reports, newest first.
  Future<NotificationList> notifications() async =>
      NotificationList((await client.get('/api/v1/notifications') as Map).cast<String, dynamic>());

  Future<void> markNotificationsRead(List<String> keys) async =>
      client.post('/api/v1/notifications/read', {'keys': keys});

  Future<void> markAllNotificationsRead() async => client.post('/api/v1/notifications/read-all');

  // --- Full backup (administrators) ---
  Future<BackupStatus> backupStatus() async =>
      BackupStatus((await client.get('/api/v1/backup/status') as Map).cast<String, dynamic>());

  Future<DownloadedFile> exportBackup() => client.download('/api/v1/backup/export', null, const Duration(minutes: 15));

  /// Adds only what is missing; existing records are never changed.
  Future<RestoreResult> restoreBackup(String fileName, Uint8List bytes) async => RestoreResult(
    (await client.upload('/api/v1/backup/restore', 'file', fileName, bytes, fields: {'confirm': 'RESTORE'}) as Map)
        .cast<String, dynamic>(),
  );

  Future<Json> settings() async => (await client.get('/api/v1/settings') as Map).cast();
  Future<Json> saveSettings(Json value) async => (await client.put('/api/v1/settings', value) as Map).cast();
}

/// The senior citizen app's endpoints: the public lookup and the authorized
/// representative request. Every call proves who is asking with the OSCA ID
/// and birth date, sent in the body.
class LookupApi {
  LookupApi(this.client);
  final ApiClient client;

  Future<LookupResult> lookup({required String oscaId, required String birthDate}) async => LookupResult(
    (await client.post('/api/v1/public/lookup', {'osca_id': oscaId, 'birth_date': birthDate}) as Map).cast(),
  );

  /// The representative card and the latest request with its timeline.
  Future<ProxyStatus> proxyStatus({required String oscaId, required String birthDate}) async => ProxyStatus(
    (await client.post('/api/v1/public/proxy-requests/status', {'osca_id': oscaId, 'birth_date': birthDate}) as Map)
        .cast(),
  );

  /// Sends a new request ([resubmit] false) or fixes one marked Incomplete.
  /// Returns {reference_no, status, submitted_at, updated_at}.
  Future<Json> submitProxyRequest({
    required String oscaId,
    required String birthDate,
    required Json form,
    bool resubmit = false,
  }) async => (await client.post(
    resubmit ? '/api/v1/public/proxy-requests/resubmit' : '/api/v1/public/proxy-requests',
    {'osca_id': oscaId, 'birth_date': birthDate, ...form},
  ) as Map).cast();

  /// Uploads one document ([docKey] is one of OSCA's 8 requirements) to the
  /// senior's open request.
  Future<ProxyFile> uploadProxyFile({
    required String oscaId,
    required String birthDate,
    required String docKey,
    required String fileName,
    required Uint8List bytes,
  }) async => ProxyFile(
    (await client.upload(
      '/api/v1/public/proxy-requests/files',
      'file',
      fileName,
      bytes,
      fields: {'osca_id': oscaId, 'birth_date': birthDate, 'doc_key': docKey},
    ) as Map).cast(),
  );

  /// Removes a file OSCA has not accepted yet.
  Future<void> removeProxyFile({required String oscaId, required String birthDate, required String fileId}) async {
    await client.post('/api/v1/public/proxy-requests/files/remove', {
      'osca_id': oscaId,
      'birth_date': birthDate,
      'file_id': fileId,
    });
  }
}
