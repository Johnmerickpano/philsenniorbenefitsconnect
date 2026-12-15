// NET2 guide, section 10: starts the API.
// It listens on 127.0.0.1 only, so nobody can reach port 3000 directly.
// Outside traffic must come in through Cloudflare Tunnel -> Nginx -> here.
require('dotenv').config({ quiet: true });

const pool = require('./db');
const { createApp } = require('./app');

const port = Number(process.env.PORT) || 3000;
const app = createApp({ pool, jwtSecret: process.env.JWT_SECRET });

app.listen(port, '127.0.0.1', () => {
    console.log(`API running on port ${port}`);
});
