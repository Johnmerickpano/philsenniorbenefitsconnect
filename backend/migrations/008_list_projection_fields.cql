-- 008_list_projection_fields: denormalized columns so list screens need no per-row reads.
-- Reconstructed on 2026-11-27 from the live schema (the original file was not committed).

ALTER TABLE psbc.beneficiaries_by_barangay ADD (
  benefit_status text,
  civil_status text,
  created_at timestamp,
  first_name text,
  last_name text,
  middle_name text,
  ncsc_reg_no text,
  row_version bigint,
  sex text,
  suffix text
);

ALTER TABLE psbc.beneficiaries_by_status ADD (
  benefit_status text,
  civil_status text,
  created_at timestamp,
  first_name text,
  last_name text,
  middle_name text,
  ncsc_reg_no text,
  row_version bigint,
  sex text,
  suffix text
);
