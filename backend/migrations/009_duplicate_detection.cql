-- 009_duplicate_detection: candidate lookups for possible-duplicate checks and remembered decisions.
-- Reconstructed on 2026-11-27 from the live schema (the original file was not committed).

-- Same birth date is the strongest duplicate signal.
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
  PRIMARY KEY ((birth_date), beneficiary_id)
) WITH CLUSTERING ORDER BY (beneficiary_id ASC);

-- Normalized full-name key ("last|first|middle", lowercase, no accents).
CREATE TABLE IF NOT EXISTS psbc.beneficiaries_by_name_key (
  name_key text,
  beneficiary_id uuid,
  barangay_code text,
  birth_date date,
  osca_id text,
  record_status text,
  PRIMARY KEY ((name_key), beneficiary_id)
) WITH CLUSTERING ORDER BY (beneficiary_id ASC);

-- A pair marked "not a duplicate" (or merged) is never flagged again.
-- pair_key = the two beneficiary ids sorted and joined with ':'.
CREATE TABLE IF NOT EXISTS psbc.duplicate_pair_decisions (
  pair_key text PRIMARY KEY,
  decided_at timestamp,
  decided_by uuid,
  decision text,
  flag_id timeuuid,
  remarks text,
  rule text
);
