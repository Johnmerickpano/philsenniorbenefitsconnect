// Run with:  npm test
// These tests use a fake in-memory "database", so MySQL is not needed.
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../app');

function fakePool() {
    const users = [];
    return {
        users,
        async execute(sql, params) {
            if (sql.startsWith('INSERT INTO users')) {
                const [fullname, email, password] = params;
                if (users.some(u => u.email === email)) {
                    const err = new Error('dup');
                    err.code = 'ER_DUP_ENTRY';
                    throw err;
                }
                users.push({ id: users.length + 1, fullname, email, password, created_at: new Date() });
                return [{ insertId: users.length }];
            }
            if (sql.includes('WHERE email = ?')) {
                return [users.filter(u => u.email === params[0])];
            }
            if (sql.includes('WHERE id = ?')) {
                return [users.filter(u => u.id === params[0])
                    .map(({ id, fullname, email, created_at }) => ({ id, fullname, email, created_at }))];
            }
            throw new Error('unexpected SQL: ' + sql);
        }
    };
}

let server, base, pool;

before(async () => {
    pool = fakePool();
    const app = createApp({ pool, jwtSecret: 'test-secret-123', authLimit: 100 });
    server = app.listen(0, '127.0.0.1');
    await new Promise(r => server.once('listening', r));
    base = `http://127.0.0.1:${server.address().port}`;
});

after(() => server.close());

const post = (path, body) => fetch(base + path, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body)
});

test('GET / says the API is running', async () => {
    const res = await fetch(base + '/');
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { message: 'Mobile Application API is running' });
});

test('register, login, then read profile', async () => {
    let res = await post('/api/register', { fullname: 'Juan Dela Cruz', email: 'Juan@Example.com', password: 'Password123!' });
    assert.equal(res.status, 201);

    assert.notEqual(pool.users[0].password, 'Password123!', 'password must be hashed');

    res = await post('/api/register', { fullname: 'Juan Again', email: 'juan@example.com', password: 'Password123!' });
    assert.equal(res.status, 409);

    res = await post('/api/login', { email: 'juan@example.com', password: 'wrong-password' });
    assert.equal(res.status, 401);

    res = await post('/api/login', { email: 'juan@example.com', password: 'Password123!' });
    assert.equal(res.status, 200);
    const { token, user } = await res.json();
    assert.ok(token);
    assert.equal(user.fullname, 'Juan Dela Cruz');
    assert.equal(user.password, undefined);

    res = await fetch(base + '/api/profile', { headers: { Authorization: `Bearer ${token}` } });
    assert.equal(res.status, 200);
    const profile = await res.json();
    assert.equal(profile.email, 'juan@example.com');
    assert.equal(profile.password, undefined);
});

test('register rejects bad input', async () => {
    assert.equal((await post('/api/register', { fullname: 'A', email: 'not-an-email', password: 'Password123!' })).status, 400);
    assert.equal((await post('/api/register', { fullname: 'A', email: 'a@b.com', password: 'short' })).status, 400);
    assert.equal((await post('/api/register', { email: 'a@b.com', password: 'Password123!' })).status, 400);
});

test('profile needs a valid token', async () => {
    assert.equal((await fetch(base + '/api/profile')).status, 401);
    const res = await fetch(base + '/api/profile', { headers: { Authorization: 'Bearer fake.token.here' } });
    assert.equal(res.status, 401);
});

test('broken JSON gives 400', async () => {
    const res = await fetch(base + '/api/login', {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{bad'
    });
    assert.equal(res.status, 400);
});

test('login is rate limited', async () => {
    const app = createApp({ pool: fakePool(), jwtSecret: 'x', authLimit: 3 });
    const s = app.listen(0, '127.0.0.1');
    await new Promise(r => s.once('listening', r));
    const url = `http://127.0.0.1:${s.address().port}/api/login`;
    const statuses = [];
    for (let i = 0; i < 4; i++) {
        const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{"email":"a@b.com","password":"x"}' });
        statuses.push(r.status);
    }
    s.close();
    assert.deepEqual(statuses, [401, 401, 401, 429]);
});

test('refuses to start without a real JWT secret', () => {
    assert.throws(() => createApp({ pool: fakePool(), jwtSecret: 'YOUR_GENERATED_SECRET' }));
    assert.throws(() => createApp({ pool: fakePool() }));
});
