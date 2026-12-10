-- PhilSenior Benefits Connect: complete ScyllaDB schema (keyspace psbc).
-- Generated from the local database after migrations 001-011, so it matches
-- what the backend code expects. Run it once in the ScyllaDB Cloud CQL console
-- (or: cqlsh <node> -u <user> -p <pass> -f schema.cql). Safe to re-run.
--
-- BEFORE RUNNING: replace AWS_AP_SOUTHEAST_1 below with your datacenter name
-- exactly as shown in the cluster's Connect tab (it must match SCYLLA_DC).
--
-- Replication factor 3 needs at least 3 nodes in that datacenter. The backend
-- uses LOCAL_QUORUM (2 of 3 replicas must answer). If your cluster has fewer
-- nodes, lower the 3 to the number of nodes, or every query will fail.
--
-- tablets are disabled because the code uses lightweight transactions (IF NOT
-- EXISTS / IF ...). If your ScyllaDB version rejects the "tablets" option, remove
-- "AND tablets = {'enabled': false}" from the keyspace statement.

CREATE KEYSPACE IF NOT EXISTS psbc
  WITH replication = {'class': 'NetworkTopologyStrategy', 'AWS_AP_SOUTHEAST_1': 3}
  AND durable_writes = true
  AND tablets = {'enabled': false};

-- Tables (55)

CREATE TABLE IF NOT EXISTS psbc.activation_codes_by_hash (
    code_hash text,
    beneficiary_id uuid,
    expires_at timestamp,
    issued_at timestamp,
    issued_by uuid,
    used boolean,
    PRIMARY KEY (code_hash)
);

CREATE TABLE IF NOT EXISTS psbc.app_settings (
    setting_key text,
    setting_value text,
    updated_at timestamp,
    updated_by uuid,
    PRIMARY KEY (setting_key)
);

CREATE TABLE IF NOT EXISTS psbc.audit_by_actor (
    actor_id uuid,
    event_id timeuuid,
    action text,
    actor_role text,
    entity_id text,
    entity_type text,
    event_time timestamp,
    result text,
    PRIMARY KEY (actor_id, event_id)
) WITH CLUSTERING ORDER BY (event_id DESC);

CREATE TABLE IF NOT EXISTS psbc.audit_by_day (
    day_bucket date,
    event_id timeuuid,
    action text,
    actor_id uuid,
    actor_role text,
    after_json text,
    before_json text,
    entity_id text,
    entity_type text,
    event_time timestamp,
    ip_address text,
    request_id text,
    result text,
    PRIMARY KEY (day_bucket, event_id)
) WITH CLUSTERING ORDER BY (event_id DESC);

CREATE TABLE IF NOT EXISTS psbc.audit_by_entity (
    entity_type text,
    entity_id text,
    event_id timeuuid,
    action text,
    actor_id uuid,
    actor_role text,
    after_json text,
    before_json text,
    event_time timestamp,
    result text,
    PRIMARY KEY ((entity_type, entity_id), event_id)
) WITH CLUSTERING ORDER BY (event_id DESC);

CREATE TABLE IF NOT EXISTS psbc.barangays_by_city (
    city_code text,
    barangay_code text,
    barangay_name text,
    psgc_code text,
    sort_order int,
    PRIMARY KEY (city_code, barangay_code)
) WITH CLUSTERING ORDER BY (barangay_code ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_barangay (
    barangay_code text,
    sort_name text,
    beneficiary_id uuid,
    barangay_name text,
    benefit_status text,
    birth_date date,
    civil_status text,
    created_at timestamp,
    display_name text,
    first_name text,
    last_claim_at timestamp,
    last_name text,
    middle_name text,
    ncsc_reg_no text,
    osca_id text,
    payout_hold boolean,
    record_status text,
    review_flag text,
    row_version bigint,
    sex text,
    suffix text,
    updated_at timestamp,
    PRIMARY KEY (barangay_code, sort_name, beneficiary_id)
) WITH CLUSTERING ORDER BY (sort_name ASC, beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_birth_date (
    birth_date date,
    beneficiary_id uuid,
    barangay_code text,
    first_name text,
    last_name text,
    middle_name text,
    ncsc_reg_no text,
    osca_id text,
    record_status text,
    PRIMARY KEY (birth_date, beneficiary_id)
) WITH CLUSTERING ORDER BY (beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_created_quarter (
    year_quarter text,
    created_at timestamp,
    beneficiary_id uuid,
    PRIMARY KEY (year_quarter, created_at, beneficiary_id)
) WITH CLUSTERING ORDER BY (created_at DESC, beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_id (
    beneficiary_id uuid,
    archive_reason text,
    archived_at timestamp,
    archived_by uuid,
    barangay_code text,
    barangay_name text,
    benefit_status text,
    birth_date date,
    city_municipality text,
    civil_status text,
    created_at timestamp,
    created_by uuid,
    first_name text,
    last_claim_at timestamp,
    last_name text,
    last_verified_at timestamp,
    last_verified_by uuid,
    middle_name text,
    ncsc_reg_no text,
    osca_id text,
    payout_hold boolean,
    province text,
    record_status text,
    region text,
    row_version bigint,
    sex text,
    sort_name text,
    suffix text,
    updated_at timestamp,
    updated_by uuid,
    PRIMARY KEY (beneficiary_id)
);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_name_key (
    name_key text,
    beneficiary_id uuid,
    barangay_code text,
    birth_date date,
    osca_id text,
    record_status text,
    PRIMARY KEY (name_key, beneficiary_id)
) WITH CLUSTERING ORDER BY (beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_ncsc (
    ncsc_reg_no text,
    beneficiary_id uuid,
    osca_id text,
    record_status text,
    PRIMARY KEY (ncsc_reg_no, beneficiary_id)
) WITH CLUSTERING ORDER BY (beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_osca_id (
    osca_id text,
    beneficiary_id uuid,
    created_at timestamp,
    PRIMARY KEY (osca_id)
);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_status (
    record_status text,
    barangay_code text,
    sort_name text,
    beneficiary_id uuid,
    barangay_name text,
    benefit_status text,
    birth_date date,
    civil_status text,
    created_at timestamp,
    display_name text,
    first_name text,
    last_claim_at timestamp,
    last_name text,
    middle_name text,
    ncsc_reg_no text,
    osca_id text,
    payout_hold boolean,
    review_flag text,
    row_version bigint,
    sex text,
    suffix text,
    updated_at timestamp,
    PRIMARY KEY ((record_status, barangay_code), sort_name, beneficiary_id)
) WITH CLUSTERING ORDER BY (sort_name ASC, beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_city (
    city_code text,
    sort_name text,
    beneficiary_id uuid,
    barangay_code text,
    barangay_name text,
    birth_date date,
    display_name text,
    last_claim_at timestamp,
    osca_id text,
    payout_hold boolean,
    record_status text,
    review_flag text,
    updated_at timestamp,
    PRIMARY KEY (city_code, sort_name, beneficiary_id)
) WITH CLUSTERING ORDER BY (sort_name ASC, beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiaries_city_by_status (
    record_status text,
    sort_name text,
    beneficiary_id uuid,
    barangay_code text,
    barangay_name text,
    birth_date date,
    display_name text,
    last_claim_at timestamp,
    osca_id text,
    payout_hold boolean,
    review_flag text,
    updated_at timestamp,
    PRIMARY KEY (record_status, sort_name, beneficiary_id)
) WITH CLUSTERING ORDER BY (sort_name ASC, beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiary_search (
    barangay_code text,
    name_prefix text,
    sort_name text,
    beneficiary_id uuid,
    display_name text,
    osca_id text,
    record_status text,
    PRIMARY KEY ((barangay_code, name_prefix), sort_name, beneficiary_id)
) WITH CLUSTERING ORDER BY (sort_name ASC, beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.beneficiary_status_history (
    beneficiary_id uuid,
    changed_at timestamp,
    event_id timeuuid,
    changed_by uuid,
    new_status text,
    old_status text,
    remarks text,
    PRIMARY KEY (beneficiary_id, changed_at, event_id)
) WITH CLUSTERING ORDER BY (changed_at DESC, event_id DESC);

CREATE TABLE IF NOT EXISTS psbc.concern_updates (
    concern_id timeuuid,
    update_id timeuuid,
    author_id uuid,
    author_role text,
    message text,
    new_status text,
    visible_to_citizen boolean,
    PRIMARY KEY (concern_id, update_id)
) WITH CLUSTERING ORDER BY (update_id ASC);

CREATE TABLE IF NOT EXISTS psbc.concerns_by_beneficiary (
    beneficiary_id uuid,
    created_at timestamp,
    concern_id timeuuid,
    status text,
    subject text,
    updated_at timestamp,
    PRIMARY KEY (beneficiary_id, created_at, concern_id)
) WITH CLUSTERING ORDER BY (created_at DESC, concern_id DESC);

CREATE TABLE IF NOT EXISTS psbc.concerns_by_id (
    concern_id timeuuid,
    assigned_to uuid,
    beneficiary_id uuid,
    category text,
    created_at timestamp,
    description text,
    resolved_at timestamp,
    status text,
    subject text,
    submitted_by uuid,
    updated_at timestamp,
    PRIMARY KEY (concern_id)
);

CREATE TABLE IF NOT EXISTS psbc.concerns_open (
    status text,
    created_at timestamp,
    concern_id timeuuid,
    assigned_to uuid,
    beneficiary_id uuid,
    category text,
    subject text,
    PRIMARY KEY (status, created_at, concern_id)
) WITH CLUSTERING ORDER BY (created_at ASC, concern_id ASC);

CREATE TABLE IF NOT EXISTS psbc.dashboard_metric_snapshots (
    metric_key text,
    month_bucket text,
    captured_at timestamp,
    metric_value bigint,
    PRIMARY KEY (metric_key, month_bucket)
) WITH CLUSTERING ORDER BY (month_bucket DESC);

CREATE TABLE IF NOT EXISTS psbc.dashboard_metrics_cache (
    metric_key text,
    computed_at timestamp,
    metric_value bigint,
    PRIMARY KEY (metric_key)
);

CREATE TABLE IF NOT EXISTS psbc.duplicate_pair_decisions (
    pair_key text,
    decided_at timestamp,
    decided_by uuid,
    decision text,
    flag_id timeuuid,
    remarks text,
    rule text,
    PRIMARY KEY (pair_key)
);

CREATE TABLE IF NOT EXISTS psbc.id_sequences (
    sequence_name text,
    last_value bigint,
    PRIMARY KEY (sequence_name)
);

CREATE TABLE IF NOT EXISTS psbc.idempotency_keys (
    idempotency_key text,
    created_at timestamp,
    request_hash text,
    result_ref text,
    user_id uuid,
    PRIMARY KEY (idempotency_key)
) WITH default_time_to_live = 86400;

CREATE TABLE IF NOT EXISTS psbc.import_batches_by_id (
    batch_id uuid,
    column_mapping text,
    completed_at timestamp,
    confirmed_at timestamp,
    confirmed_by uuid,
    created_at timestamp,
    created_by uuid,
    duplicate_rows int,
    error_rows int,
    file_hash text,
    file_name text,
    job_type text,
    report_type text,
    status text,
    summary text,
    total_rows int,
    valid_rows int,
    PRIMARY KEY (batch_id)
);

CREATE TABLE IF NOT EXISTS psbc.import_batches_by_month (
    month_bucket text,
    created_at timestamp,
    batch_id uuid,
    created_by uuid,
    file_name text,
    job_type text,
    report_type text,
    status text,
    summary text,
    PRIMARY KEY (month_bucket, created_at, batch_id)
) WITH CLUSTERING ORDER BY (created_at DESC, batch_id ASC);

CREATE TABLE IF NOT EXISTS psbc.import_errors_by_batch (
    batch_id uuid,
    row_number int,
    error_code text,
    field_name text,
    message text,
    PRIMARY KEY (batch_id, row_number, error_code)
) WITH CLUSTERING ORDER BY (row_number ASC, error_code ASC)
    AND default_time_to_live = 2592000;

CREATE TABLE IF NOT EXISTS psbc.import_file_hashes (
    file_hash text,
    batch_id uuid,
    created_at timestamp,
    PRIMARY KEY (file_hash)
);

CREATE TABLE IF NOT EXISTS psbc.import_rows_by_batch (
    batch_id uuid,
    row_number int,
    action text,
    normalized_json text,
    raw_json text,
    row_status text,
    PRIMARY KEY (batch_id, row_number)
) WITH CLUSTERING ORDER BY (row_number ASC)
    AND default_time_to_live = 2592000;

CREATE TABLE IF NOT EXISTS psbc.notifications_by_user (
    user_id uuid,
    notification_id timeuuid,
    body text,
    category text,
    is_read boolean,
    title text,
    PRIMARY KEY (user_id, notification_id)
) WITH CLUSTERING ORDER BY (notification_id DESC);

CREATE TABLE IF NOT EXISTS psbc.payout_claims_by_beneficiary (
    beneficiary_id uuid,
    recorded_at timestamp,
    schedule_id uuid,
    claim_method text,
    rep_id uuid,
    PRIMARY KEY (beneficiary_id, recorded_at, schedule_id)
) WITH CLUSTERING ORDER BY (recorded_at DESC, schedule_id ASC);

CREATE TABLE IF NOT EXISTS psbc.payout_claims_by_schedule_method (
    schedule_id uuid,
    claim_method text,
    beneficiary_id uuid,
    recorded_at timestamp,
    recorded_by uuid,
    remarks text,
    rep_id uuid,
    PRIMARY KEY ((schedule_id, claim_method), beneficiary_id)
) WITH CLUSTERING ORDER BY (beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.payout_schedules_by_id (
    schedule_id uuid,
    amount_per_beneficiary decimal,
    applicable_barangay_codes set<text>,
    created_at timestamp,
    created_by uuid,
    instructions text,
    payout_date date,
    payout_time time,
    published_at timestamp,
    published_by uuid,
    row_version bigint,
    status text,
    title text,
    updated_at timestamp,
    updated_by uuid,
    venue_address text,
    venue_name text,
    year_quarter text,
    PRIMARY KEY (schedule_id)
);

CREATE TABLE IF NOT EXISTS psbc.proxy_registry (
    verification_status text,
    sort_name text,
    beneficiary_id uuid,
    rep_id uuid,
    barangay_name text,
    beneficiary_condition text,
    beneficiary_name text,
    doc_id text,
    doc_letter text,
    doc_life text,
    doc_med text,
    doc_osca_id text,
    doc_photo text,
    doc_body_photo text,
    doc_barangay text,
    doc_relationship text,
    home_visit boolean,
    id_key text,
    id_number_last4 text,
    id_type text,
    osca_id text,
    relationship text,
    rep_name text,
    source text,
    updated_at timestamp,
    PRIMARY KEY (verification_status, sort_name, beneficiary_id, rep_id)
) WITH CLUSTERING ORDER BY (sort_name ASC, beneficiary_id ASC, rep_id ASC);

CREATE TABLE IF NOT EXISTS psbc.proxy_request_events (
    request_id timeuuid,
    event_id timeuuid,
    actor_name text,
    event_type text,
    note text,
    status text,
    PRIMARY KEY (request_id, event_id)
) WITH CLUSTERING ORDER BY (event_id ASC);

CREATE TABLE IF NOT EXISTS psbc.proxy_request_files (
    request_id timeuuid,
    file_id timeuuid,
    chunk_count int,
    content_type text,
    doc_key text,
    file_name text,
    review text,
    review_note text,
    reviewed_at timestamp,
    reviewed_by_name text,
    size_bytes int,
    uploaded_at timestamp,
    PRIMARY KEY (request_id, file_id)
) WITH CLUSTERING ORDER BY (file_id ASC);

CREATE TABLE IF NOT EXISTS psbc.proxy_file_chunks (
    file_id timeuuid,
    chunk_no int,
    data blob,
    PRIMARY KEY (file_id, chunk_no)
) WITH CLUSTERING ORDER BY (chunk_no ASC);

CREATE TABLE IF NOT EXISTS psbc.proxy_requests_by_beneficiary (
    beneficiary_id uuid,
    request_id timeuuid,
    reference_no text,
    status text,
    updated_at timestamp,
    PRIMARY KEY (beneficiary_id, request_id)
) WITH CLUSTERING ORDER BY (request_id DESC);

CREATE TABLE IF NOT EXISTS psbc.proxy_requests_by_id (
    request_id timeuuid,
    barangay_code text,
    barangay_name text,
    beneficiary_id uuid,
    beneficiary_name text,
    condition text,
    condition_details text,
    decided_at timestamp,
    decided_by uuid,
    decided_by_name text,
    home_visit boolean,
    id_key text,
    id_number_last4 text,
    id_type text,
    osca_id text,
    reference_no text,
    relationship text,
    rep_id uuid,
    rep_mobile text,
    rep_name text,
    resubmitted boolean,
    source text,
    staff_note text,
    status text,
    submitted_at timestamp,
    updated_at timestamp,
    PRIMARY KEY (request_id)
);

CREATE TABLE IF NOT EXISTS psbc.proxy_requests_by_status (
    status text,
    updated_at timestamp,
    request_id timeuuid,
    barangay_code text,
    barangay_name text,
    beneficiary_id uuid,
    beneficiary_name text,
    condition text,
    home_visit boolean,
    id_key text,
    id_number_last4 text,
    id_type text,
    osca_id text,
    reference_no text,
    relationship text,
    rep_mobile text,
    rep_name text,
    resubmitted boolean,
    source text,
    submitted_at timestamp,
    PRIMARY KEY (status, updated_at, request_id)
) WITH CLUSTERING ORDER BY (updated_at DESC, request_id ASC);

CREATE TABLE IF NOT EXISTS psbc.rate_limit_events (
    bucket_key text,
    event_id timeuuid,
    PRIMARY KEY (bucket_key, event_id)
) WITH CLUSTERING ORDER BY (event_id DESC)
    AND default_time_to_live = 3600;

CREATE TABLE IF NOT EXISTS psbc.refresh_tokens_by_hash (
    token_hash text,
    expires_at timestamp,
    family_id uuid,
    issued_at timestamp,
    replaced_by_hash text,
    revoked boolean,
    user_id uuid,
    PRIMARY KEY (token_hash)
);

CREATE TABLE IF NOT EXISTS psbc.refresh_tokens_by_user (
    user_id uuid,
    token_hash text,
    PRIMARY KEY (user_id, token_hash)
) WITH CLUSTERING ORDER BY (token_hash ASC);

CREATE TABLE IF NOT EXISTS psbc.representatives_by_beneficiary (
    beneficiary_id uuid,
    rep_id uuid,
    auth_status text,
    beneficiary_condition text,
    doc_id text,
    doc_letter text,
    doc_life text,
    doc_med text,
    doc_osca_id text,
    doc_relationship text,
    doc_photo text,
    doc_body_photo text,
    doc_barangay text,
    home_visit boolean,
    visit_status text,
    visited_on date,
    visit_validated_by uuid,
    visit_validated_by_name text,
    visit_notes text,
    id_key text,
    id_number_last4 text,
    id_type text,
    letter_is_spa boolean,
    proof_of_life_date date,
    relationship text,
    remarks text,
    rep_mobile text,
    rep_name text,
    request_id timeuuid,
    requested_at timestamp,
    revoked_at timestamp,
    revoked_by uuid,
    source text,
    user_id uuid,
    valid_from date,
    valid_until date,
    verification_status text,
    verified_at timestamp,
    verified_by uuid,
    PRIMARY KEY (beneficiary_id, rep_id)
) WITH CLUSTERING ORDER BY (rep_id ASC);

CREATE TABLE IF NOT EXISTS psbc.representatives_by_user (
    user_id uuid,
    beneficiary_id uuid,
    rep_id uuid,
    PRIMARY KEY (user_id, beneficiary_id)
) WITH CLUSTERING ORDER BY (beneficiary_id ASC);

CREATE TABLE IF NOT EXISTS psbc.review_flags_by_beneficiary (
    beneficiary_id uuid,
    raised_at timestamp,
    flag_id timeuuid,
    flag_type text,
    status text,
    PRIMARY KEY (beneficiary_id, raised_at, flag_id)
) WITH CLUSTERING ORDER BY (raised_at DESC, flag_id DESC);

CREATE TABLE IF NOT EXISTS psbc.review_flags_by_id (
    flag_id timeuuid,
    beneficiary_id uuid,
    decided_at timestamp,
    decided_by uuid,
    decision text,
    decision_remarks text,
    evidence map<text, text>,
    flag_type text,
    hold_payout boolean,
    match_score int,
    pending_status text,
    raised_at timestamp,
    raised_by uuid,
    reason text,
    related_beneficiary_id uuid,
    reported_by text,
    source text,
    status text,
    PRIMARY KEY (flag_id)
);

CREATE TABLE IF NOT EXISTS psbc.review_flags_closed (
    flag_type text,
    month_bucket text,
    decided_at timestamp,
    flag_id timeuuid,
    beneficiary_id uuid,
    decision text,
    status text,
    PRIMARY KEY ((flag_type, month_bucket), decided_at, flag_id)
) WITH CLUSTERING ORDER BY (decided_at DESC, flag_id DESC);

CREATE TABLE IF NOT EXISTS psbc.review_flags_open (
    flag_type text,
    raised_at timestamp,
    flag_id timeuuid,
    beneficiary_id uuid,
    match_score int,
    pending_status text,
    reason text,
    related_beneficiary_id uuid,
    status text,
    PRIMARY KEY (flag_type, raised_at, flag_id)
) WITH CLUSTERING ORDER BY (raised_at ASC, flag_id ASC);

CREATE TABLE IF NOT EXISTS psbc.schedule_history (
    schedule_id uuid,
    event_id timeuuid,
    action text,
    changed_at timestamp,
    changed_by uuid,
    summary text,
    PRIMARY KEY (schedule_id, event_id)
) WITH CLUSTERING ORDER BY (event_id DESC);

CREATE TABLE IF NOT EXISTS psbc.schedules_by_barangay (
    barangay_code text,
    year_quarter text,
    payout_date date,
    schedule_id uuid,
    amount_per_beneficiary decimal,
    instructions text,
    payout_time time,
    published_at timestamp,
    title text,
    updated_at timestamp,
    venue_address text,
    venue_name text,
    PRIMARY KEY ((barangay_code, year_quarter), payout_date, schedule_id)
) WITH CLUSTERING ORDER BY (payout_date ASC, schedule_id ASC);

CREATE TABLE IF NOT EXISTS psbc.schedules_by_quarter_status (
    year_quarter text,
    status text,
    payout_date date,
    schedule_id uuid,
    payout_time time,
    title text,
    venue_name text,
    PRIMARY KEY ((year_quarter, status), payout_date, schedule_id)
) WITH CLUSTERING ORDER BY (payout_date ASC, schedule_id ASC);

CREATE TABLE IF NOT EXISTS psbc.schema_migrations (
    version text,
    applied_at timestamp,
    description text,
    PRIMARY KEY (version)
);

CREATE TABLE IF NOT EXISTS psbc.staff_by_role (
    user_role text,
    user_id uuid,
    email text,
    full_name text,
    is_active boolean,
    staff_id text,
    username text,
    PRIMARY KEY (user_role, user_id)
) WITH CLUSTERING ORDER BY (user_id ASC);

CREATE TABLE IF NOT EXISTS psbc.users_by_email (
    email text,
    created_at timestamp,
    user_id uuid,
    PRIMARY KEY (email)
);

CREATE TABLE IF NOT EXISTS psbc.users_by_id (
    user_id uuid,
    beneficiary_id uuid,
    created_at timestamp,
    created_by uuid,
    email text,
    failed_login_count int,
    full_name text,
    is_active boolean,
    last_login_at timestamp,
    locked_until timestamp,
    must_change_password boolean,
    password_hash text,
    staff_id text,
    updated_at timestamp,
    user_role text,
    username text,
    PRIMARY KEY (user_id)
);

CREATE TABLE IF NOT EXISTS psbc.users_by_staff_id (
    staff_id text,
    created_at timestamp,
    user_id uuid,
    PRIMARY KEY (staff_id)
);

CREATE TABLE IF NOT EXISTS psbc.users_by_username (
    username text,
    created_at timestamp,
    user_id uuid,
    PRIMARY KEY (username)
);

-- Reference data the app needs: Oroquieta City barangays (from migration 006).
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'apil', 'Apil', 1);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'binuangan', 'Binuangan', 2);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'bolibol', 'Bolibol', 3);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'buenavista', 'Buenavista', 4);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'bunga', 'Bunga', 5);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'buntawan', 'Buntawan', 6);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'burgos', 'Burgos', 7);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'canubay', 'Canubay', 8);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'ciriaco-c-pastrano', 'Ciriaco C. Pastrano', 9);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'clarin-settlement', 'Clarin Settlement', 10);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dolipos-alto', 'Dolipos Alto', 11);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dolipos-bajo', 'Dolipos Bajo', 12);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dulapo', 'Dulapo', 13);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dullan-norte', 'Dullan Norte', 14);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'dullan-sur', 'Dullan Sur', 15);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'lamac-lower', 'Lamac Lower', 16);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'lamac-upper', 'Lamac Upper', 17);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'langcangan-lower', 'Langcangan Lower', 18);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'langcangan-proper', 'Langcangan Proper', 19);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'langcangan-upper', 'Langcangan Upper', 20);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'layawan', 'Layawan', 21);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'loboc-lower', 'Loboc Lower', 22);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'loboc-upper', 'Loboc Upper', 23);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'malindang', 'Malindang', 24);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'mialen', 'Mialen', 25);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'mobod', 'Mobod', 26);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'paypayan', 'Paypayan', 27);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'pines', 'Pines', 28);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'poblacion-i', 'Poblacion I', 29);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'poblacion-ii', 'Poblacion II', 30);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'rizal-lower', 'Rizal Lower', 31);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'rizal-upper', 'Rizal Upper', 32);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'san-vicente-alto', 'San Vicente Alto', 33);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'san-vicente-bajo', 'San Vicente Bajo', 34);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'sebucal', 'Sebucal', 35);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'senote', 'Senote', 36);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'taboc-norte', 'Taboc Norte', 37);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'taboc-sur', 'Taboc Sur', 38);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'talairon', 'Talairon', 39);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'talic', 'Talic', 40);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'tipan', 'Tipan', 41);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'toliyok', 'Toliyok', 42);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'tuyabang-alto', 'Tuyabang Alto', 43);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'tuyabang-bajo', 'Tuyabang Bajo', 44);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'tuyabang-proper', 'Tuyabang Proper', 45);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'victoria', 'Victoria', 46);
INSERT INTO psbc.barangays_by_city (city_code, barangay_code, barangay_name, sort_order) VALUES ('oroquieta-city', 'villaflor', 'Villaflor', 47);

-- Mark migrations 001-011 as applied, so infrastructure/scripts/migrate.ps1
-- never re-runs them against this keyspace.
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('001', '001_auth', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('002', '002_beneficiaries', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('003', '003_schedules_claims', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('004', '004_cases_reviews_audit', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('005', '005_imports', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('006', '006_masterlist_fields', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('007', '007_id_sequences', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('008', '008_list_projection_fields', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('009', '009_duplicate_detection', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('010', '010_osca_dashboard', toTimestamp(now()));
INSERT INTO psbc.schema_migrations (version, description, applied_at) VALUES ('011', '011_payout_updated_at', toTimestamp(now()));
