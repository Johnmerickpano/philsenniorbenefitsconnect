-- 016_proxy_home_visit: the home-visit validation log of a representative
-- (shown when the senior is bedridden or a home visit is needed). Only
-- additions: nothing is recreated or changed, and older rows stay empty.
--
-- visit_status: PENDING (visit still to be done) | VISITED (visited and confirmed).
-- visited_on: the date of the visit. visit_validated_by / visit_validated_by_name:
-- the OSCA staff who recorded the visit (set by the server from the login).
-- The quarterly "valid until" date already exists (valid_until): the server now
-- sets it to the verified date + 90 days when a representative becomes Active.

ALTER TABLE psbc.representatives_by_beneficiary ADD (visit_status text, visited_on date,
  visit_validated_by uuid, visit_validated_by_name text, visit_notes text);
