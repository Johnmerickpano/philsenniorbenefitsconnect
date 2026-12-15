// NET2 guide, section 9 step 2: the MySQL connection pool.
// A "pool" keeps up to 10 open connections to MySQL and reuses them,
// so every request does not have to log in to MySQL again.
require('dotenv').config({ quiet: true });

const mysql = require('mysql2/promise');

const pool = mysql.createPool({
    host: process.env.DB_HOST,
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
    database: process.env.DB_NAME,
    waitForConnections: true,
    connectionLimit: 10
});

module.exports = pool;
