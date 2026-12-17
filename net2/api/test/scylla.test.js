// Checks users.js against a real ScyllaDB with the schema loaded.
// Skipped unless you ask for it, because it needs ScyllaDB running:
//   SCYLLA_TEST=1 npm test
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createClient } = require('../db');
const { createUserStore } = require('../users');

const skip = !process.env.SCYLLA_TEST && 'set SCYLLA_TEST=1 to run against ScyllaDB';
let client, users;

before(async () => {
    if (skip) return;
    client = createClient();
    await client.connect();
    users = createUserStore(client);
});

after(async () => {
    if (client) await client.shutdown();
});

test('create, find by email, find by id, refuse a second email', { skip }, async () => {
    const email = `test${Date.now()}@example.com`;
    assert.equal(await users.create({ fullname: 'Juan', email, passwordHash: 'hash' }), true);
    assert.equal(await users.create({ fullname: 'Copy', email, passwordHash: 'hash2' }), false);

    const byEmail = await users.findByEmail(email);
    assert.equal(byEmail.fullname, 'Juan');
    assert.equal(byEmail.passwordHash, 'hash');

    const byId = await users.findById(byEmail.id);
    assert.equal(byId.email, email);
    assert.equal(byId.passwordHash, undefined);
    assert.ok(byId.created_at instanceof Date);

    assert.equal(await users.findByEmail('nobody@example.com'), null);
    assert.equal(await users.findById('not-a-uuid'), null);
    assert.equal(await users.findById('00000000-0000-0000-0000-000000000000'), null);
});

test('two people registering the same email at once: only one wins', { skip }, async () => {
    const email = `race${Date.now()}@example.com`;
    const results = await Promise.all(Array.from({ length: 5 }, (_, i) =>
        users.create({ fullname: `P${i}`, email, passwordHash: 'h' })));
    assert.equal(results.filter(Boolean).length, 1);
});
