-- 007_id_sequences: monotonically increasing sequences (e.g. OSCA ID numbers), updated with LWT.
-- Reconstructed on 2026-11-27 from the live schema (the original file was not committed).

CREATE TABLE IF NOT EXISTS psbc.id_sequences (
  sequence_name text PRIMARY KEY,
  last_value bigint
);
