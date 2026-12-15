// NET2 guide, section 10: the REST API.
// The routes are built in createApp() so the tests can pass in a fake
// database. server.js passes in the real MySQL pool.
const express = require('express');
const helmet = require('helmet');
const { rateLimit } = require('express-rate-limit');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function createApp({ pool, jwtSecret, authLimit = 10 }) {
    if (!jwtSecret || jwtSecret === 'YOUR_GENERATED_SECRET') {
        throw new Error('JWT_SECRET is missing. Run: openssl rand -hex 32');
    }

    const app = express();

    // Nginx sits in front of this API, so trust the IP it forwards
    // (needed for the rate limiter to see the real phone's IP).
    app.set('trust proxy', 1);
    app.use(helmet());
    app.use(express.json({ limit: '10kb' }));

    // Section 16 step 3 asks for login rate limiting:
    // at most `authLimit` register/login tries per IP every 15 minutes.
    const authLimiter = rateLimit({
        windowMs: 15 * 60 * 1000,
        limit: authLimit,
        standardHeaders: 'draft-7',
        legacyHeaders: false,
        message: { message: 'Too many attempts. Try again in 15 minutes.' }
    });

    // API test
    app.get('/', (req, res) => {
        res.json({ message: 'Mobile Application API is running' });
    });

    // User registration
    app.post('/api/register', authLimiter, async (req, res) => {
        try {
            const fullname = typeof req.body.fullname === 'string' ? req.body.fullname.trim() : '';
            const email = typeof req.body.email === 'string' ? req.body.email.trim().toLowerCase() : '';
            const password = typeof req.body.password === 'string' ? req.body.password : '';

            if (!fullname || fullname.length > 150 ||
                !EMAIL_PATTERN.test(email) || email.length > 150 ||
                password.length < 8 || password.length > 72) {
                return res.status(400).json({ message: 'Invalid registration details' });
            }

            const hashedPassword = await bcrypt.hash(password, 12);

            await pool.execute(
                'INSERT INTO users (fullname, email, password) VALUES (?, ?, ?)',
                [fullname, email, hashedPassword]
            );

            res.status(201).json({ message: 'Registration successful' });
        } catch (error) {
            if (error.code === 'ER_DUP_ENTRY') {
                return res.status(409).json({ message: 'Email already registered' });
            }
            console.error(error);
            res.status(500).json({ message: 'Server error' });
        }
    });

    // User login
    app.post('/api/login', authLimiter, async (req, res) => {
        try {
            const email = typeof req.body.email === 'string' ? req.body.email.trim().toLowerCase() : '';
            const password = typeof req.body.password === 'string' ? req.body.password : '';

            if (!email || !password) {
                return res.status(400).json({ message: 'Email and password are required' });
            }

            const [users] = await pool.execute(
                'SELECT id, fullname, email, password FROM users WHERE email = ?',
                [email]
            );

            if (!users.length) {
                return res.status(401).json({ message: 'Invalid credentials' });
            }

            const user = users[0];
            const valid = await bcrypt.compare(password, user.password);

            if (!valid) {
                return res.status(401).json({ message: 'Invalid credentials' });
            }

            const token = jwt.sign(
                { id: user.id, email: user.email },
                jwtSecret,
                { expiresIn: '1h' }
            );

            res.json({
                message: 'Login successful',
                token,
                user: { id: user.id, fullname: user.fullname, email: user.email }
            });
        } catch (error) {
            console.error(error);
            res.status(500).json({ message: 'Server error' });
        }
    });

    // Authentication middleware: checks the "Authorization: Bearer <token>" header.
    function authenticate(req, res, next) {
        const header = req.headers.authorization;

        if (!header || !header.startsWith('Bearer ')) {
            return res.status(401).json({ message: 'Authentication required' });
        }

        try {
            req.user = jwt.verify(header.substring(7), jwtSecret);
            next();
        } catch {
            res.status(401).json({ message: 'Invalid or expired token' });
        }
    }

    // Retrieve authenticated profile (never returns the password hash)
    app.get('/api/profile', authenticate, async (req, res) => {
        try {
            const [users] = await pool.execute(
                'SELECT id, fullname, email, created_at FROM users WHERE id = ?',
                [req.user.id]
            );

            if (!users.length) {
                return res.status(404).json({ message: 'User not found' });
            }

            res.json(users[0]);
        } catch (error) {
            console.error(error);
            res.status(500).json({ message: 'Server error' });
        }
    });

    // Bad JSON body -> 400 instead of an HTML error page
    app.use((err, req, res, next) => {
        if (err.type === 'entity.parse.failed' || err.type === 'entity.too.large') {
            return res.status(400).json({ message: 'Invalid request body' });
        }
        console.error(err);
        res.status(500).json({ message: 'Server error' });
    });

    return app;
}

module.exports = { createApp };
