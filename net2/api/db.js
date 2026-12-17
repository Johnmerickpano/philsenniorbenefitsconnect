// NET2 guide, section 9 step 2, ScyllaDB version.
// cassandra-driver speaks CQL, the language ScyllaDB understands.
// One Client keeps a few open connections to ScyllaDB and reuses them,
// so every request does not have to connect again.
require('dotenv').config({ quiet: true });

const cassandra = require('cassandra-driver');

function createClient() {
    const options = {
        contactPoints: [process.env.DB_HOST || '127.0.0.1'],
        protocolOptions: { port: Number(process.env.DB_PORT) || 9042 },
        localDataCenter: process.env.DB_DATACENTER || 'datacenter1',
        keyspace: process.env.DB_KEYSPACE || 'mobile_app_db'
    };

    // Only needed if you turned on ScyllaDB passwords (optional, see README).
    if (process.env.DB_USER) {
        options.authProvider = new cassandra.auth.PlainTextAuthProvider(
            process.env.DB_USER, process.env.DB_PASSWORD || '');
    }

    return new cassandra.Client(options);
}

module.exports = { createClient };
