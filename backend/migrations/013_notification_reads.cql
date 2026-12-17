-- 013_notification_reads: which dashboard notifications each staff member has read.
-- Notifications themselves are not stored: they are built live from the review
-- queue, security reports and published payouts. item_key = "<source>:<id>".
-- Read marks expire after 120 days (older notifications are no longer listed).
CREATE TABLE IF NOT EXISTS psbc.notification_reads_by_user (
  user_id uuid,
  item_key text,
  read_at timestamp,
  PRIMARY KEY ((user_id), item_key)
) WITH default_time_to_live = 10368000;
