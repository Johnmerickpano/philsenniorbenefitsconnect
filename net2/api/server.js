// NET2 guide, section 10: starts the API.
// It listens on 127.0.0.1 only, so nobody can reach port 3000 directly.
// Outside traffic must come in through Cloudflare Tunnel -> Nginx -> here.
require('dotenv').config({ quiet: true });

const { createClient } = require('./db');
const { createUserStore } = require('./users');
const { createApp } = require('./app');

async function main() {
    const client = createClient();
    // If ScyllaDB is not up yet this throws and the program stops.
    // systemd (mobile-api.service) then tries again 5 seconds later.
    await client.connect();
    console.log('Connected to ScyllaDB');

    const port = Number(process.env.PORT) || 3000;
    const app = createApp({ users: createUserStore(client), jwtSecret: process.env.JWT_SECRET });

    app.listen(port, '127.0.0.1', () => {
        console.log(`API running on port ${port}`);
    });
}

main().catch(error => {
    console.error('Could not start the API:', error.message);
    process.exit(1);
});
