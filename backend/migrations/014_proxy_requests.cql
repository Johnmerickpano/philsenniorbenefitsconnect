-- 014_proxy_requests: online authorized-representative (proxy) requests from the
-- senior citizen app, plus the source (APP / WALK_IN) and new documents of a
-- registered representative. Only additions: nothing is recreated or changed.
--
-- Two different statuses, kept apart on purpose:
--   * request status (online review, these new tables):
--       FOR_REVIEW -> VERIFIED | INCOMPLETE | DENIED ; INCOMPLETE -> FOR_REVIEW on resubmit
--   * registry verification_status (office document check, unchanged):
--       INCOMPLETE ("Awaiting documents") | PENDING ("Documents being checked") | VERIFIED ("Active")
--
-- Older rows: an empty source means WALK_IN; an empty doc_photo means "not recorded".

-- ---------- Registered representatives: source, request link, new documents ----------
-- id_key: keyed hash (HMAC-SHA256, truncated) of the representative's full ID number,
-- used only to tell whether two registrations are the same person. The ID number
-- itself is never stored, only its last four characters (id_number_last4).
-- letter_is_spa: the authorization letter is a Special Power of Attorney instead.
ALTER TABLE psbc.representatives_by_beneficiary ADD (
  source text,
  request_id timeuuid,
  id_key text,
  rep_mobile text,
  doc_photo text,
  letter_is_spa boolean
);
ALTER TABLE psbc.proxy_registry ADD (source text, id_type text, id_key text, doc_photo text);

-- ---------- Requests (main table) ----------
-- reference_no: PRX-<year>-<5 digits>, from id_sequences ('proxy_request_<year>').
-- condition: BEDRIDDEN | SEVERELY_ILL | MOBILITY_IMPAIRED | OTHER
-- source: APP (sent from the senior app) | WALK_IN (registered at the OSCA office)
-- rep_id: the registered representative created when the request was verified.
CREATE TABLE IF NOT EXISTS psbc.proxy_requests_by_id (
  request_id timeuuid PRIMARY KEY,
  reference_no text,
  source text,
  status text,
  beneficiary_id uuid,
  osca_id text,
  beneficiary_name text,
  barangay_code text,
  barangay_name text,
  condition text,
  condition_details text,
  home_visit boolean,
  rep_name text,
  relationship text,
  rep_mobile text,
  id_type text,
  id_number_last4 text,
  id_key text,
  staff_note text,
  decided_by uuid,
  decided_by_name text,
  decided_at timestamp,
  rep_id uuid,
  resubmitted boolean,
  submitted_at timestamp,
  updated_at timestamp
);

-- Staff list: one partition per request status, newest activity first.
-- A status change deletes the old row and writes the new one.
CREATE TABLE IF NOT EXISTS psbc.proxy_requests_by_status (
  status text,
  updated_at timestamp,
  request_id timeuuid,
  reference_no text,
  source text,
  beneficiary_id uuid,
  osca_id text,
  beneficiary_name text,
  barangay_code text,
  barangay_name text,
  condition text,
  home_visit boolean,
  rep_name text,
  relationship text,
  rep_mobile text,
  id_type text,
  id_number_last4 text,
  id_key text,
  resubmitted boolean,
  submitted_at timestamp,
  PRIMARY KEY ((status), updated_at, request_id)
) WITH CLUSTERING ORDER BY (updated_at DESC, request_id ASC);

-- A senior's requests, newest first (the app shows the latest one).
CREATE TABLE IF NOT EXISTS psbc.proxy_requests_by_beneficiary (
  beneficiary_id uuid,
  request_id timeuuid,
  reference_no text,
  status text,
  updated_at timestamp,
  PRIMARY KEY ((beneficiary_id), request_id)
) WITH CLUSTERING ORDER BY (request_id DESC);

-- Timeline of one request.
-- event_type: SUBMITTED | RESUBMITTED | MARKED_INCOMPLETE | VERIFIED | DENIED | WALK_IN_REGISTERED
CREATE TABLE IF NOT EXISTS psbc.proxy_request_events (
  request_id timeuuid,
  event_id timeuuid,
  event_type text,
  status text,
  note text,
  actor_name text,
  PRIMARY KEY ((request_id), event_id)
) WITH CLUSTERING ORDER BY (event_id ASC);
