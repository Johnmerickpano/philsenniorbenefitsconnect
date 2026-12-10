-- 015_proxy_request_files: documents uploaded from the senior app with an online
-- representative request, and the two checklist items that complete OSCA's
-- 8 requirements. Only additions: nothing is recreated or changed.
--
-- OSCA's checklist (document key -> requirement):
--   doc_med          1. Medical certificate or clinical abstract
--   doc_letter       2. Authorization letter (signed, or thumbmark witnessed by the barangay)
--   doc_body_photo   3. Whole-body picture of the senior in bed           (new)
--   doc_photo        4. Proof-of-life picture: senior and representative together
--   doc_osca_id      5. Senior's OSCA ID (original and photocopies)
--   doc_id           6. Representative's valid government ID
--   doc_relationship 7. Proof of relationship (PSA birth / marriage certificate)
--   doc_barangay     8. Barangay certification (only if required)       (new)
-- Older rows: an empty value means "not recorded" and does not change their status.

ALTER TABLE psbc.representatives_by_beneficiary ADD (doc_body_photo text, doc_barangay text);
ALTER TABLE psbc.proxy_registry ADD (doc_body_photo text, doc_barangay text);

-- ---------- Uploaded files of a request ----------
-- doc_key: one of the keys above.
-- review: UPLOADED (waiting) | ACCEPTED | REJECTED (a new upload is needed; see review_note).
-- The bytes are in proxy_file_chunks (256 KiB per chunk). Only OSCA staff can
-- open a file, and every view is audit-logged. The app never downloads them back.
CREATE TABLE IF NOT EXISTS psbc.proxy_request_files (
  request_id timeuuid,
  file_id timeuuid,
  doc_key text,
  file_name text,
  content_type text,
  size_bytes int,
  chunk_count int,
  review text,
  review_note text,
  reviewed_by_name text,
  reviewed_at timestamp,
  uploaded_at timestamp,
  PRIMARY KEY ((request_id), file_id)
) WITH CLUSTERING ORDER BY (file_id ASC);

CREATE TABLE IF NOT EXISTS psbc.proxy_file_chunks (
  file_id timeuuid,
  chunk_no int,
  data blob,
  PRIMARY KEY ((file_id), chunk_no)
) WITH CLUSTERING ORDER BY (chunk_no ASC);
