-- 010_osca_dashboard: staff login identifiers, design statuses, city-wide listings,
-- proxy registry, review evidence, batch/export jobs, settings.
-- Only additions: existing tables are extended with ALTER, nothing is recreated.
--
-- New record_status values used by the application (column is text, no DDL needed):
--   BEDRIDDEN_PROXY | DECEASED | TRANSFERRED   (in addition to the 001-002 values)

-- ---------- Staff login: "Staff ID or email" ----------
ALTER TABLE psbc.users_by_id ADD staff_id text;
ALTER TABLE psbc.staff_by_role ADD (staff_id text, email text);

-- Unique staff ID (LWT INSERT ... IF NOT EXISTS), e.g. 'OSCA-0142'. Stored upper-case.
CREATE TABLE IF NOT EXISTS psbc.users_by_staff_id (
  staff_id text PRIMARY KEY,
  user_id uuid,
  created_at timestamp
);

-- Unique login e-mail (LWT). Stored lower-case.
CREATE TABLE IF NOT EXISTS psbc.users_by_email (
  email text PRIMARY KEY,
  user_id uuid,
  created_at timestamp
);

-- ---------- Beneficiary fields shown on the dashboard ----------
ALTER TABLE psbc.beneficiaries_by_id ADD (payout_hold boolean, last_claim_at timestamp);
ALTER TABLE psbc.beneficiaries_by_barangay ADD (barangay_name text, payout_hold boolean, last_claim_at timestamp);
ALTER TABLE psbc.beneficiaries_by_status ADD (barangay_name text, payout_hold boolean, last_claim_at timestamp);

-- City-wide list ("All barangays"). One partition per city; ~15k rows at OSCA scale.
CREATE TABLE IF NOT EXISTS psbc.beneficiaries_city (
  city_code text,
  sort_name text,
  beneficiary_id uuid,
  osca_id text,
  display_name text,
  barangay_code text,
  barangay_name text,
  birth_date date,
  record_status text,
  review_flag text,
  payout_hold boolean,
  last_claim_at timestamp,
  updated_at timestamp,
  PRIMARY KEY ((city_code), sort_name, beneficiary_id)
) WITH CLUSTERING ORDER BY (sort_name ASC, beneficiary_id ASC);

-- City-wide list filtered by status; COUNT(*) per partition feeds the status tabs.
CREATE TABLE IF NOT EXISTS psbc.beneficiaries_city_by_status (
  record_status text,
  sort_name text,
  beneficiary_id uuid,
  osca_id text,
  display_name text,
  barangay_code text,
  barangay_name text,
  birth_date date,
  review_flag text,
  payout_hold boolean,
  last_claim_at timestamp,
  updated_at timestamp,
  PRIMARY KEY ((record_status), sort_name, beneficiary_id)
) WITH CLUSTERING ORDER BY (sort_name ASC, beneficiary_id ASC);

-- "+N added this quarter".
CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_created_quarter (
  year_quarter text,
  created_at timestamp,
  beneficiary_id uuid,
  PRIMARY KEY ((year_quarter), created_at, beneficiary_id)
) WITH CLUSTERING ORDER BY (created_at DESC, beneficiary_id ASC);

-- ---------- Proxy & bedridden registry ----------
-- Document status values: MISSING | SUBMITTED | VERIFIED | NOT_REQUIRED
-- beneficiary_condition: BEDRIDDEN | MOBILITY_IMPAIRED | OTHER
ALTER TABLE psbc.representatives_by_beneficiary ADD (
  beneficiary_condition text,
  home_visit boolean,
  doc_letter text,
  doc_id text,
  doc_med text,
  verification_status text
);

-- Registry listing. verification_status: VERIFIED | PENDING | INCOMPLETE (derived on write).
-- Revoked/expired representatives are removed from this table.
CREATE TABLE IF NOT EXISTS psbc.proxy_registry (
  verification_status text,
  sort_name text,
  beneficiary_id uuid,
  rep_id uuid,
  beneficiary_name text,
  osca_id text,
  barangay_name text,
  beneficiary_condition text,
  home_visit boolean,
  rep_name text,
  relationship text,
  id_number_last4 text,
  doc_letter text,
  doc_id text,
  doc_med text,
  updated_at timestamp,
  PRIMARY KEY ((verification_status), sort_name, beneficiary_id, rep_id)
) WITH CLUSTERING ORDER BY (sort_name ASC, beneficiary_id ASC, rep_id ASC);

-- ---------- Review flags: evidence, match score, staged status changes ----------
-- evidence keys: PSA_DEATH_CERTIFICATE, BARANGAY_REPORT, TRANSFER_CERTIFICATE ... values: MISSING | SUBMITTED | VERIFIED
-- pending_status: a status change requested by staff that is applied only when the flag is approved.
ALTER TABLE psbc.review_flags_by_id ADD (
  match_score int,
  evidence map<text, text>,
  reported_by text,
  pending_status text,
  hold_payout boolean
);
ALTER TABLE psbc.review_flags_open ADD (match_score int, pending_status text);

-- ---------- Batch jobs: imports and exports share the "recent batch jobs" list ----------
-- job_type: IMPORT | EXPORT ; report_type for exports: MASTERLIST | QUARTERLY | LIQUIDATION | PROXY_REGISTRY
ALTER TABLE psbc.import_batches_by_id ADD (job_type text, report_type text, summary text);
ALTER TABLE psbc.import_batches_by_month ADD (job_type text, report_type text, summary text, created_by uuid);

-- ---------- Settings (Admin only) ----------
CREATE TABLE IF NOT EXISTS psbc.app_settings (
  setting_key text PRIMARY KEY,
  setting_value text,
  updated_at timestamp,
  updated_by uuid
);
