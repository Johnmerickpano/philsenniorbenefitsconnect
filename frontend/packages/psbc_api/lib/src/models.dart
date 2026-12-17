// Models for the API responses. All values come from the backend; nothing here
// has defaults that could be mistaken for real data.

typedef Json = Map<String, dynamic>;

String? _s(Object? v) => v == null ? null : '$v';
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
int? _iOrNull(Object? v) => v == null ? null : _i(v);
bool _b(Object? v) => v == true;
DateTime? _dt(Object? v) => v == null ? null : DateTime.tryParse('$v');
List<Json> _list(Object? v) => v is List ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : [];
Map<String, int> _counts(Object? v) => v is Map ? v.map((k, value) => MapEntry('$k', _i(value))) : <String, int>{};

class Profile {
  Profile(this.json);
  final Json json;
  String get userId => json['user_id'] as String;
  String get fullName => json['full_name'] as String? ?? '';
  String get firstName => json['first_name'] as String? ?? fullName;
  String get staffId => json['staff_id'] as String? ?? '';
  String? get email => _s(json['email']);
  String get role => json['role'] as String? ?? '';
  String get roleLabel => json['role_label'] as String? ?? role;
  bool get isAdmin => _b(json['is_admin']);
  bool get mustChangePassword => _b(json['must_change_password']);
  DateTime? get lastLoginAt => _dt(json['last_login_at']);
  DateTime? get createdAt => _dt(json['created_at']);
  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }
}

class StaffMember extends Profile {
  StaffMember(super.json);
  bool get isActive => _b(json['is_active']);
  DateTime? get lockedUntil => _dt(json['locked_until']);
}

class Barangay {
  Barangay(this.code, this.name);
  final String code;
  final String name;
}

class Meta {
  Meta(Json json)
    : barangays = _list(json['barangays']).map((b) => Barangay(b['code'] as String, b['name'] as String)).toList(),
      statuses = (json['statuses'] as List? ?? []).map((e) => '$e').toList(),
      verificationRequired = (json['statuses_requiring_verification'] as List? ?? []).map((e) => '$e').toList(),
      currentQuarter = json['current_quarter'] as String? ?? '';
  final List<Barangay> barangays;
  final List<String> statuses;
  final List<String> verificationRequired;
  final String currentQuarter;

  String barangayName(String? code) =>
      barangays.firstWhere((b) => b.code == code, orElse: () => Barangay(code ?? '', code ?? '—')).name;
}

class DashboardSummary {
  DashboardSummary(this.json);
  final Json json;
  String get quarter => json['quarter'] as String? ?? '';
  int get totalRecords => _i(json['total_records']);
  int get addedThisQuarter => _i(json['added_this_quarter']);
  int get activePensioners => _i(json['active_pensioners']);
  Map<String, int> get statusCounts => _counts(json['status_counts']);
  int get representativeTotal => _i((json['representative_claims'] as Map?)?['total']);
  int get awaitingDocumentCheck => _i((json['representative_claims'] as Map?)?['awaiting_document_check']);
  int get flaggedTotal => _i((json['flagged'] as Map?)?['total']);
  int get flaggedDuplicates => _i((json['flagged'] as Map?)?['duplicates']);
  int get flaggedDeceased => _i((json['flagged'] as Map?)?['deceased_checks']);
  int get flaggedOther => _i((json['flagged'] as Map?)?['other']);

  /// The most recent full backup, or null when none was made yet.
  BackupEvent? get lastBackup => BackupEvent.from(json['last_backup']);
}

class RecordRow {
  RecordRow(this.json);
  final Json json;
  String get id => json['beneficiary_id'] as String;
  String? get oscaId => _s(json['osca_id']);
  String get displayName => _s(json['display_name']) ?? '—';
  String get sortName => json['sort_name'] as String? ?? '';
  String? get barangayCode => _s(json['barangay_code']);
  String? get barangayName => _s(json['barangay_name']);
  int? get age => _iOrNull(json['age']);
  String get status => json['record_status'] as String? ?? '';
  String? get reviewFlag => _s(json['review_flag']);
  bool get payoutHold => _b(json['payout_hold']);
  DateTime? get lastClaimAt => _dt(json['last_claim_at']);
}

class Paged<T> {
  Paged(this.items, {required this.page, required this.totalPages, required this.total, this.counts = const {}});
  final List<T> items;
  final int page;
  final int totalPages;
  final int total;
  final Map<String, int> counts;
}

/// The full record as shown in review/compare and the edit form.
class RecordSummary {
  RecordSummary(this.json);
  final Json json;
  String get id => json['beneficiary_id'] as String;
  String? get oscaId => _s(json['osca_id']);
  String get displayName => json['display_name'] as String? ?? '—';
  String? get lastName => _s(json['last_name']);
  String? get firstName => _s(json['first_name']);
  String? get middleName => _s(json['middle_name']);
  String? get suffix => _s(json['suffix']);
  String? get birthDate => _s(json['birth_date']);
  int? get age => _iOrNull(json['age']);
  String? get sex => _s(json['sex']);
  String? get civilStatus => _s(json['civil_status']);
  String? get ncscRegNo => _s(json['ncsc_reg_no']);
  String? get barangayName => _s(json['barangay_name']);
  String get status => json['record_status'] as String? ?? '';
  bool get payoutHold => _b(json['payout_hold']);
  DateTime? get lastClaimAt => _dt(json['last_claim_at']);
  DateTime? get createdAt => _dt(json['created_at']);
}

class RecordDetail {
  RecordDetail(Json json)
    : record = RecordSummary((json['record'] as Map).cast<String, dynamic>()),
      rowVersion = _i(json['row_version']),
      barangayCode = _s(json['barangay_code']),
      history = _list(json['history']),
      openFlags = _list(json['open_flags']).map(ReviewFlag.new).toList();
  final RecordSummary record;
  final int rowVersion;
  final String? barangayCode;
  final List<Json> history;
  final List<ReviewFlag> openFlags;
}

class ReviewFlag {
  ReviewFlag(this.json);
  final Json json;
  String get id => json['flag_id'] as String;
  String get type => json['flag_type'] as String? ?? '';
  String get status => json['status'] as String? ?? '';
  String? get reason => _s(json['reason']);
  String? get reportedBy => _s(json['reported_by']);
  String? get pendingStatus => _s(json['pending_status']);
  int? get matchScore => _iOrNull(json['match_score']);
  bool get holdPayout => _b(json['hold_payout']);
  DateTime? get raisedAt => _dt(json['raised_at']);
  Map<String, String> get evidence =>
      (json['evidence'] as Map?)?.map((k, v) => MapEntry('$k', '$v')) ?? <String, String>{};
  RecordSummary? get beneficiary =>
      json['beneficiary'] is Map ? RecordSummary((json['beneficiary'] as Map).cast<String, dynamic>()) : null;
  RecordSummary? get related =>
      json['related'] is Map ? RecordSummary((json['related'] as Map).cast<String, dynamic>()) : null;
}

class ProxyEntry {
  ProxyEntry(this.json);
  final Json json;
  String get beneficiaryId => json['beneficiary_id'] as String;
  String get repId => json['rep_id'] as String;
  String get beneficiaryName => json['beneficiary_name'] as String? ?? '—';
  String? get oscaId => _s(json['osca_id']);
  String? get barangayName => _s(json['barangay_name']);
  String? get condition => _s(json['beneficiary_condition']);
  bool get homeVisit => _b(json['home_visit']);
  String get repName => json['rep_name'] as String? ?? '—';
  String? get relationship => _s(json['relationship']);
  String get idMasked => json['id_masked'] as String? ?? '••••';
  String get docLetter => json['doc_letter'] as String? ?? 'MISSING';
  String get docId => json['doc_id'] as String? ?? 'MISSING';
  String get docMed => json['doc_med'] as String? ?? 'MISSING';

  /// Documents added later; null on registrations that never recorded them.
  String? get docOscaId => _s(json['doc_osca_id']);
  String? get docRelationship => _s(json['doc_relationship']);
  String? get docLife => _s(json['doc_life']);
  String get verification => json['verification_status'] as String? ?? '';
  // Restricted details (only from the audited details endpoint).
  String? get idType => _s(json['id_type']);
  String? get idLast4 => _s(json['id_number_last4']);
  String? get authStatus => _s(json['auth_status']);
  String? get validFrom => _s(json['valid_from']);
  String? get validUntil => _s(json['valid_until']);
  DateTime? get verifiedAt => _dt(json['verified_at']);
  DateTime? get requestedAt => _dt(json['requested_at']);
  String? get remarks => _s(json['remarks']);

  /// Date of the latest proof of life (YYYY-MM-DD).
  String? get proofOfLifeDate => _s(json['proof_of_life_date']);

  /// Photo of the senior and representative together (added last; null on older rows).
  String? get docPhoto => _s(json['doc_photo']);
  String? get docBodyPhoto => _s(json['doc_body_photo']);
  String? get docBarangay => _s(json['doc_barangay']);
  bool get letterIsSpa => _b(json['letter_is_spa']);

  /// AWAITING_DOCUMENTS | DOCUMENTS_CHECKING | ACTIVE | REVOKED
  String get stage => json['stage'] as String? ?? '';

  /// APP (online request) or WALK_IN.
  String get source => json['source'] as String? ?? 'WALK_IN';

  /// SECOND_DEGREE or FLAGGED (staff decide; caretaker certificate needed).
  String get relationshipDegree => json['relationship_degree'] as String? ?? '';
  bool get overLimit => _b(json['over_limit']);
  String? get repMobile => _s(json['rep_mobile']);
  String? get requestId => _s(json['request_id']);

  /// Reference of the request record (PRX-YYYY-NNNNN); details only.
  String? get referenceNo => _s(json['reference_no']);

  /// CURRENT | EXPIRING_SOON | EXPIRED, or null without an end date.
  String? get validity {
    final v = _s(json['validity']);
    return v == null || v.isEmpty ? null : v;
  }

  /// Checklist keys whose digital copy OSCA accepted in the online request.
  List<String> get onlineAccepted =>
      json['online_accepted'] is List ? (json['online_accepted'] as List).map((e) => '$e').toList() : const [];

  /// Home-visit validation log: PENDING | VISITED, or null when never recorded.
  String? get visitStatus {
    final v = _s(json['visit_status']);
    return v == null || v.isEmpty ? null : v;
  }

  String? get visitedOn => _s(json['visited_on']);
  String? get visitValidatedByName {
    final v = _s(json['visit_validated_by_name']);
    return v == null || v.isEmpty ? null : v;
  }

  String get visitNotes => json['visit_notes'] as String? ?? '';
}

/// What the claim stub prints, with the time the print was audit-logged.
class ProxyClaimStub {
  ProxyClaimStub(this.json);
  final Json json;
  ProxyEntry get representative => ProxyEntry((json['representative'] as Map? ?? const {}).cast());
  DateTime? get printedAt => _dt(json['printed_at']);
  String get printedBy => json['printed_by'] as String? ?? '';
}

/// Active representatives of a senior, the limit, and any open online request.
class ProxyCapacity {
  ProxyCapacity(this.json);
  final Json json;
  int get active => _i(json['active']);
  int get max => json['max'] == null ? 1 : _i(json['max']);
  bool get overLimit => _b(json['over_limit']);
  OpenProxyRequest? get openRequest =>
      json['open_request'] is Map ? OpenProxyRequest((json['open_request'] as Map).cast<String, dynamic>()) : null;
}

class OpenProxyRequest {
  OpenProxyRequest(this.json);
  final Json json;
  String get id => json['request_id'] as String? ?? '';
  String get referenceNo => json['reference_no'] as String? ?? '';
  String get status => json['status'] as String? ?? '';
}

/// An authorized-representative request (online from the app, or a walk-in record).
class ProxyRequest {
  ProxyRequest(this.json);
  final Json json;
  String get id => json['request_id'] as String? ?? '';
  String get referenceNo => json['reference_no'] as String? ?? '';

  /// APP | WALK_IN
  String get source => json['source'] as String? ?? 'APP';

  /// FOR_REVIEW | INCOMPLETE | VERIFIED | DENIED
  String get status => json['status'] as String? ?? '';
  String get beneficiaryId => json['beneficiary_id'] as String? ?? '';
  String get oscaId => json['osca_id'] as String? ?? '';
  String get beneficiaryName => json['beneficiary_name'] as String? ?? '—';
  String get barangayName => json['barangay_name'] as String? ?? '';
  String get condition => json['condition'] as String? ?? '';
  String get conditionDetails => json['condition_details'] as String? ?? '';
  bool get homeVisit => _b(json['home_visit']);
  String get repName => json['rep_name'] as String? ?? '—';
  String get relationship => json['relationship'] as String? ?? '';
  String get relationshipDegree => json['relationship_degree'] as String? ?? '';
  String get repMobile => json['rep_mobile'] as String? ?? '';
  String get idType => json['id_type'] as String? ?? '';
  String get idMasked => json['id_masked'] as String? ?? '••••';
  String get staffNote => json['staff_note'] as String? ?? '';
  String get decidedByName => json['decided_by_name'] as String? ?? '';
  DateTime? get decidedAt => _dt(json['decided_at']);
  String get repId => json['rep_id'] as String? ?? '';
  bool get resubmitted => _b(json['resubmitted']);
  DateTime? get submittedAt => _dt(json['submitted_at']);
  DateTime? get updatedAt => _dt(json['updated_at']);
}

/// One automatic check in the request review panel.
class ProxyCheck {
  ProxyCheck(this.json);
  final Json json;
  String get code => json['code'] as String? ?? '';

  /// OK | WARN | BLOCK
  String get level => json['level'] as String? ?? '';
  String get message => json['message'] as String? ?? '';
}

/// One step of a request's timeline.
class ProxyEvent {
  ProxyEvent(this.json);
  final Json json;

  /// SUBMITTED | RESUBMITTED | MARKED_INCOMPLETE | VERIFIED | DENIED | WALK_IN_REGISTERED
  String get type => json['event_type'] as String? ?? '';
  String get status => json['status'] as String? ?? '';
  String get note => json['note'] as String? ?? '';
  String get actorName => json['actor_name'] as String? ?? '';
  DateTime? get at => _dt(json['at']);
}

class ProxyRequestDetail {
  ProxyRequestDetail(Json json)
    : request = ProxyRequest((json['request'] as Map).cast<String, dynamic>()),
      senior = RecordSummary((json['senior'] as Map).cast<String, dynamic>()),
      recordStatus = json['record_status'] as String? ?? '',
      checks = _list(json['checks']).map(ProxyCheck.new).toList(),
      canDecide = _b(json['can_decide']),
      canVerify = _b(json['can_verify']),
      timeline = _list(json['timeline']).map(ProxyEvent.new).toList(),
      representativeStage = (json['representative'] as Map?)?['stage'] as String?,
      files = _list(json['files']).map(ProxyFile.new).toList(),
      requirements = _list(json['requirements']).map(ProxyRequirement.new).toList();
  final ProxyRequest request;
  final RecordSummary senior;
  final String recordStatus;
  final List<ProxyCheck> checks;
  final bool canDecide;
  final bool canVerify;
  final List<ProxyEvent> timeline;

  /// The registered representative's stage once the request was verified.
  final String? representativeStage;

  /// Documents uploaded from the app (online requests only).
  final List<ProxyFile> files;

  /// OSCA's 8 requirements, in order.
  final List<ProxyRequirement> requirements;
}

/// The senior app's representative card (from the lookup or the status call).
///
/// [requestStatus] is set while an online request is open or after a denial;
/// [stage] once a representative is registered; neither when there is none.
class SeniorProxy {
  SeniorProxy(this.json);
  final Json json;
  String get source => json['source'] as String? ?? '';
  String get referenceNo => json['reference_no'] as String? ?? '';
  String get requestStatus => json['request_status'] as String? ?? '';
  String get stage => json['stage'] as String? ?? '';
  String get repName => json['rep_name'] as String? ?? '';
  String get relationship => json['relationship'] as String? ?? '';
  bool get homeVisit => _b(json['home_visit']);
  String get staffNote => json['staff_note'] as String? ?? '';
  DateTime? get updatedAt => _dt(json['updated_at']);
  bool get canSubmit => _b(json['can_submit']);
  String get submitBlock => json['submit_block'] as String? ?? '';
  DateTime? get canSubmitAfter => _dt(json['can_submit_after']);

  bool get isEmpty => requestStatus.isEmpty && stage.isEmpty;
}

/// The senior's latest request as the app shows it (ID number never included).
class SeniorProxyRequest {
  SeniorProxyRequest(this.json);
  final Json json;
  String get referenceNo => json['reference_no'] as String? ?? '';
  String get source => json['source'] as String? ?? '';
  String get status => json['status'] as String? ?? '';
  String get condition => json['condition'] as String? ?? '';
  String get conditionDetails => json['condition_details'] as String? ?? '';
  bool get homeVisit => _b(json['home_visit']);
  String get repName => json['rep_name'] as String? ?? '';
  String get relationship => json['relationship'] as String? ?? '';

  /// Full only while the request waits for a fix, otherwise masked.
  String get repMobile => json['rep_mobile'] as String? ?? '';
  String get idType => json['id_type'] as String? ?? '';
  String get idLast4 => json['id_number_last4'] as String? ?? '';
  String get staffNote => json['staff_note'] as String? ?? '';
  DateTime? get submittedAt => _dt(json['submitted_at']);
  DateTime? get updatedAt => _dt(json['updated_at']);
  DateTime? get decidedAt => _dt(json['decided_at']);
  List<ProxyEvent> get timeline => _list(json['timeline']).map(ProxyEvent.new).toList();
  List<ProxyFile> get files => _list(json['files']).map(ProxyFile.new).toList();
}

class ProxyStatus {
  ProxyStatus(Json json)
    : proxy = json['proxy'] is Map ? SeniorProxy((json['proxy'] as Map).cast<String, dynamic>()) : null,
      request = json['request'] is Map ? SeniorProxyRequest((json['request'] as Map).cast<String, dynamic>()) : null;
  final SeniorProxy? proxy;
  final SeniorProxyRequest? request;
}

class Schedule {
  Schedule(this.json);
  final Json json;
  String get id => json['schedule_id'] as String;
  String get title => json['title'] as String? ?? '';
  String get quarter => json['year_quarter'] as String? ?? '';
  String get date => json['payout_date'] as String? ?? '';
  String get time => json['payout_time'] as String? ?? '';
  String get venue => json['venue_name'] as String? ?? '';
  String? get venueAddress => _s(json['venue_address']);
  List<String> get barangayCodes => (json['barangay_codes'] as List? ?? []).map((e) => '$e').toList();
  String get amount => json['amount'] as String? ?? '';
  String? get instructions => _s(json['instructions']);
  String get status => json['status'] as String? ?? '';
  int get rowVersion => _i(json['row_version']);
  DateTime? get updatedAt => _dt(json['updated_at']);
}

class BatchJob {
  BatchJob(this.json);
  final Json json;
  String get id => json['batch_id'] as String;
  String get type => json['job_type'] as String? ?? 'IMPORT';
  String? get reportType => _s(json['report_type']);
  String get fileName => json['file_name'] as String? ?? '';
  String get status => json['status'] as String? ?? '';
  String? get summary => _s(json['summary']);
  DateTime? get createdAt => _dt(json['created_at']);
  int? get totalRows => _iOrNull(json['total_rows']);
  int? get validRows => _iOrNull(json['valid_rows']);
  int? get errorRows => _iOrNull(json['error_rows']);
  int? get duplicateRows => _iOrNull(json['duplicate_rows']);
}

class ImportRow {
  ImportRow(this.json);
  final Json json;
  int get rowNumber => _i(json['row_number']);
  String get status => json['status'] as String? ?? '';
  Map<String, String> get values => (json['values'] as Map?)?.map((k, v) => MapEntry('$k', '$v')) ?? {};
  List<String> get messages => (json['messages'] as List? ?? []).map((e) => '$e').toList();
}

class AuditEntry {
  AuditEntry(this.json);
  final Json json;
  DateTime? get time => _dt(json['event_time']);
  String get action => json['action'] as String? ?? '';
  String get actorName => json['actor_name'] as String? ?? '';
  String get actorStaffId => json['actor_staff_id'] as String? ?? '';
  String get actorRole => json['actor_role'] as String? ?? '';
  String get entityType => json['entity_type'] as String? ?? '';
  String get entityId => json['entity_id'] as String? ?? '';
  String get result => json['result'] as String? ?? '';
  String? get ip => _s(json['ip_address']);
  String? get after => _s(json['after']);
  String? get before => _s(json['before']);
}

/// Public lookup result (senior citizen app).
class LookupResult {
  LookupResult(this.json);
  final Json json;
  String get fullName => json['full_name'] as String? ?? '';
  String get oscaId => json['osca_id'] as String? ?? '';
  String get barangay => json['barangay'] as String? ?? '';
  int get age => _i(json['age']);
  bool get eligible => _b(json['eligible']);
  String get eligibilityReason => json['eligibility_reason'] as String? ?? '';
  LookupPayout? get payout =>
      json['payout'] is Map ? LookupPayout((json['payout'] as Map).cast<String, dynamic>()) : null;

  /// The authorized-representative card (null from an older server).
  SeniorProxy? get proxy => json['proxy'] is Map ? SeniorProxy((json['proxy'] as Map).cast<String, dynamic>()) : null;
}

class LookupPayout {
  LookupPayout(this.json);
  final Json json;
  String get date => json['date'] as String? ?? '';
  String get time => json['time'] as String? ?? '';
  String get amount => json['amount'] as String? ?? '';
  String get venueName => json['venue_name'] as String? ?? '';
  String? get venueAddress => _s(json['venue_address']);
  String? get instructions => _s(json['instructions']);
  DateTime? get updatedAt => _dt(json['updated_at']);
}

List<Json> listOf(Object? v) => _list(v);
int intOf(Object? v) => _i(v);
Map<String, int> countsOf(Object? v) => _counts(v);

/// A security concern reported by a staff member (shown to administrators).
class SecurityReport {
  SecurityReport(this.json);
  final Json json;
  String get id => json['report_id'] as String? ?? '';
  String get category => json['category'] as String? ?? '';
  String get categoryLabel => json['category_label'] as String? ?? category;
  String get description => json['description'] as String? ?? '';
  String get reporterName => json['reporter_name'] as String? ?? '';
  String get reporterStaffId => json['reporter_staff_id'] as String? ?? '';
  DateTime? get reportedAt => _dt(json['reported_at']);
  bool get reviewed => _b(json['reviewed']);
  String? get reviewedBy => _s(json['reviewed_by']);
  DateTime? get reviewedAt => _dt(json['reviewed_at']);
}

/// One item in the notification bell (built live by the server).
class NotificationItem {
  NotificationItem(this.json);
  final Json json;
  String get key => json['key'] as String? ?? '';

  /// REVIEW | SECURITY | PAYOUT
  String get kind => json['kind'] as String? ?? '';
  String get title => json['title'] as String? ?? '';
  String get body => json['body'] as String? ?? '';
  DateTime? get at => _dt(json['at']);

  /// Dashboard route that handles the item, e.g. /review.
  String get link => json['link'] as String? ?? '/';
  bool get read => _b(json['read']);
}

class NotificationList {
  NotificationList(Json json)
    : items = _list(json['items']).map(NotificationItem.new).toList(),
      unread = _i(json['unread']),
      total = _i(json['total']);
  final List<NotificationItem> items;
  final int unread;
  final int total;
}

/// The last full backup or restore.
class BackupEvent {
  BackupEvent(this.json);
  final Json json;
  DateTime? get at => _dt(json['at']);
  String get byName => json['by_name'] as String? ?? '';
  String? get fileName => _s(json['file_name']);
  int get tables => _i(json['tables']);
  int get rows => _i(json['rows']);

  static BackupEvent? from(Object? v) => v is Map ? BackupEvent(v.cast<String, dynamic>()) : null;
}

class BackupStatus {
  BackupStatus(Json json)
    : lastBackup = BackupEvent.from(json['last_backup']),
      lastRestore = BackupEvent.from(json['last_restore']),
      leftOut = (json['left_out'] as List? ?? []).map((e) => '$e').toList(),
      maxRestoreMb = _i(json['max_restore_mb']);
  final BackupEvent? lastBackup;
  final BackupEvent? lastRestore;
  final List<String> leftOut;
  final int maxRestoreMb;
}

/// Outcome of "Restore from backup".
class RestoreResult {
  RestoreResult(this.json);
  final Json json;
  int get inserted => _i(json['inserted']);
  int get alreadyPresent => _i(json['already_present']);
  int get skippedConflict => _i(json['skipped_conflict']);
  int get invalid => _i(json['invalid']);
  DateTime? get backupCreatedAt => _dt(json['backup_created_at']);
  List<String> get problems => (json['problems'] as List? ?? []).map((e) => '$e').toList();
}

/// One of OSCA's 8 requirements for a representative.
class ProxyRequirement {
  ProxyRequirement(this.json);
  final Json json;
  String get key => json['key'] as String? ?? '';
  String get label => json['label'] as String? ?? '';
  bool get required => _b(json['required']);
}

/// A document uploaded with an online request (never its bytes).
class ProxyFile {
  ProxyFile(this.json);
  final Json json;
  String get id => json['file_id'] as String? ?? '';

  /// Which requirement: doc_med, doc_letter, doc_body_photo, doc_photo,
  /// doc_osca_id, doc_id, doc_relationship or doc_barangay.
  String get docKey => json['doc_key'] as String? ?? '';
  String get fileName => json['file_name'] as String? ?? '';
  String get contentType => json['content_type'] as String? ?? '';
  int get size => (json['size_bytes'] as num?)?.toInt() ?? 0;

  /// UPLOADED (waiting for staff) | ACCEPTED | REJECTED.
  String get review => json['review'] as String? ?? '';
  String get reviewNote => json['review_note'] as String? ?? '';
  String get reviewedByName => json['reviewed_by_name'] as String? ?? '';
  DateTime? get uploadedAt => _dt(json['uploaded_at']);
  bool get isImage => contentType.startsWith('image/');
}
