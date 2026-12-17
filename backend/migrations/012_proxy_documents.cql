-- 012_proxy_documents: extra supporting documents for authorized representatives
-- (beneficiary's OSCA ID photocopy, proof of relationship, proof of life and its date).
-- Rows registered before this migration leave them empty ("not recorded").
ALTER TABLE psbc.representatives_by_beneficiary ADD (doc_osca_id text, doc_relationship text, doc_life text, proof_of_life_date date);
ALTER TABLE psbc.proxy_registry ADD (doc_osca_id text, doc_relationship text, doc_life text);
