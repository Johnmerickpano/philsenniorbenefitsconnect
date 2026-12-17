// All the CQL the API runs lives here, so app.js never has to know which
// database is underneath. See ../database/schema.cql for the two tables.
const { types } = require('cassandra-driver');

// prepare: true sends the query once, then only the values. Faster, and the
// values are never mixed into the query text (no CQL injection).
const OPTS = { prepare: true };

function createUserStore(client) {
    return {
        // Returns true if the user was created, false if the email is taken.
        async create({ fullname, email, passwordHash }) {
            const id = types.Uuid.random();
            const createdAt = new Date();

            // Step 1: claim the email. "IF NOT EXISTS" makes ScyllaDB write the
            // row only if nobody has this email yet. This replaces MySQL's UNIQUE.
            const claim = await client.execute(
                `INSERT INTO users_by_email (email, id, fullname, password_hash, created_at)
                 VALUES (?, ?, ?, ?, ?) IF NOT EXISTS`,
                [email, id, fullname, passwordHash, createdAt], OPTS);

            if (!claim.wasApplied()) {
                return false;
            }

            // Step 2: the same user in the table looked up by id.
            try {
                await client.execute(
                    `INSERT INTO users (id, fullname, email, password_hash, created_at)
                     VALUES (?, ?, ?, ?, ?)`,
                    [id, fullname, email, passwordHash, createdAt], OPTS);
            } catch (error) {
                // Give the email back so the person can try again.
                await client.execute('DELETE FROM users_by_email WHERE email = ? IF id = ?',
                    [email, id], OPTS).catch(() => {});
                throw error;
            }
            return true;
        },

        // For login. Returns { id, fullname, email, passwordHash } or null.
        async findByEmail(email) {
            const result = await client.execute(
                'SELECT id, fullname, email, password_hash FROM users_by_email WHERE email = ?',
                [email], OPTS);
            const row = result.first();
            return row && {
                id: row.id.toString(),
                fullname: row.fullname,
                email: row.email,
                passwordHash: row.password_hash
            };
        },

        // For the profile. Never returns the password hash. Returns null if not found.
        async findById(id) {
            let uuid;
            try {
                uuid = types.Uuid.fromString(String(id));
            } catch {
                return null;
            }
            const result = await client.execute(
                'SELECT id, fullname, email, created_at FROM users WHERE id = ?',
                [uuid], OPTS);
            const row = result.first();
            return row && {
                id: row.id.toString(),
                fullname: row.fullname,
                email: row.email,
                created_at: row.created_at
            };
        }
    };
}

module.exports = { createUserStore };
