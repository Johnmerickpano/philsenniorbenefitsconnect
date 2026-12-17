-- PhilSenior NET2: the ScyllaDB schema (this replaces the old MySQL schema.sql).
-- setup-scylla.sh loads it for you. To load it by hand:
--   sudo docker exec -i scylla cqlsh < schema.cql
--
-- How this differs from MySQL, in plain words:
--  * A "keyspace" is ScyllaDB's word for a database.
--  * There is no AUTO_INCREMENT, so each user gets a random uuid as its id.
--  * There is no UNIQUE and no JOIN. You design one table per question the app
--    asks, and you can only look rows up by their PRIMARY KEY.
--    The app asks two questions:
--      "who has this email?"  (register + login)  -> table users_by_email
--      "who has this id?"     (profile)           -> table users
--    So the same user is written into both tables. That copying is normal in ScyllaDB.
--  * The API stops two people registering the same email by writing to
--    users_by_email with "IF NOT EXISTS". ScyllaDB only writes the row if
--    that email is not there yet, and tells the API whether it worked.

-- One copy of every row, because this is a single ScyllaDB node (datacenter1).
-- tablets off: the classic data layout, which "IF NOT EXISTS" fully supports.
CREATE KEYSPACE IF NOT EXISTS mobile_app_db
WITH replication = {'class': 'NetworkTopologyStrategy', 'datacenter1': 1}
AND tablets = {'enabled': false};

USE mobile_app_db;

-- Look a user up by id (used by GET /api/profile).
CREATE TABLE IF NOT EXISTS users (
    id            uuid PRIMARY KEY,
    fullname      text,
    email         text,
    password_hash text,
    created_at    timestamp
);

-- Look a user up by email (used by register and login).
-- The email is the primary key, so one email can only belong to one user.
CREATE TABLE IF NOT EXISTS users_by_email (
    email         text PRIMARY KEY,
    id            uuid,
    fullname      text,
    password_hash text,
    created_at    timestamp
);
