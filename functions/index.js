const crypto = require('crypto');
const functions = require('firebase-functions/v1');
const admin = require('firebase-admin');
const nodemailer = require('nodemailer');

if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();
const OTP_COLLECTION = '_emailOtps';
const OTP_TTL_MS = 10 * 60 * 1000; // 10 minutes
const RESEND_COOLDOWN_MS = 60 * 1000; // 60 seconds
const MAX_ATTEMPTS = 5;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function normalizeEmail(raw) {
  return String(raw || '').trim().toLowerCase();
}

function docIdForEmail(email) {
  return crypto.createHash('sha256').update(email).digest('hex');
}

function hashOtp(otp, salt, email) {
  return crypto
    .createHash('sha256')
    .update(`${otp}:${salt}:${email}`)
    .digest('hex');
}

function setCors(res) {
  res.set('Access-Control-Allow-Origin', '*');
  res.set('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.set('Access-Control-Allow-Headers', 'Content-Type');
}

function createTransport() {
  const user = process.env.SMTP_USER;
  const pass = process.env.SMTP_PASS;
  if (!user || !pass) {
    throw new Error(
      'SMTP_USER / SMTP_PASS not configured in functions/.env'
    );
  }
  return nodemailer.createTransport({
    host: process.env.SMTP_HOST || 'smtp.gmail.com',
    port: Number(process.env.SMTP_PORT || 465),
    secure: process.env.SMTP_SECURE !== 'false',
    auth: { user, pass },
  });
}

async function getUserOrNull(email) {
  try {
    return await admin.auth().getUserByEmail(email);
  } catch (err) {
    if (err && err.code === 'auth/user-not-found') {
      return null;
    }
    throw err;
  }
}

/**
 * POST { email, mode: 'login' | 'register' }
 * Validates whether the account exists for the chosen mode, stores a salted
 * SHA-256 OTP hash with TTL/cooldown/attempt limit, and emails the 6-digit code.
 */
exports.sendEmailOtp = functions
  .region('us-central1')
  .https.onRequest(async (req, res) => {
    setCors(res);
    if (req.method === 'OPTIONS') return res.status(204).send('');
    if (req.method !== 'POST') {
      return res.status(405).json({ error: 'Method not allowed' });
    }

    try {
      const email = normalizeEmail(req.body?.email);
      const mode = req.body?.mode === 'register' ? 'register' : 'login';

      if (!EMAIL_RE.test(email)) {
        return res.status(400).json({ error: 'Enter a valid email address' });
      }

      const existing = await getUserOrNull(email);
      if (mode === 'register' && existing) {
        return res.status(409).json({
          code: 'email-already-in-use',
          error: 'Email already registered — sign in instead',
        });
      }
      if (mode === 'login' && !existing) {
        return res.status(404).json({
          code: 'user-not-found',
          error: 'No account found with that email — register first',
        });
      }

      const ref = db.collection(OTP_COLLECTION).doc(docIdForEmail(email));
      const snap = await ref.get();
      const now = Date.now();
      if (snap.exists) {
        const data = snap.data();
        const elapsed = now - (data.lastSentAt || 0);
        if (elapsed < RESEND_COOLDOWN_MS) {
          const remainingSeconds = Math.ceil(
            (RESEND_COOLDOWN_MS - elapsed) / 1000
          );
          return res.status(429).json({
            code: 'cooldown',
            remainingSeconds,
            error: `Wait ${remainingSeconds}s before requesting another code`,
          });
        }
      }

      const otp = String(crypto.randomInt(100000, 1000000));
      const salt = crypto.randomBytes(16).toString('hex');
      const otpHash = hashOtp(otp, salt, email);

      await ref.set({
        email,
        mode,
        salt,
        otpHash,
        attempts: 0,
        lastSentAt: now,
        expiresAt: now + OTP_TTL_MS,
      });

      const transporter = createTransport();
      const actionLabel = mode === 'register' ? 'complete registration' : 'sign in';
      await transporter.sendMail({
        from: process.env.SMTP_FROM || process.env.SMTP_USER,
        to: email,
        subject: `${otp} is your Cricket Scoreboard verification code`,
        text: `Your 6-digit OTP to ${actionLabel} is ${otp}. It expires in 10 minutes.`,
        html: `
          <div style="font-family:sans-serif;max-width:440px;margin:auto;padding:24px;border:1px solid #e5e7eb;border-radius:12px;">
            <h2 style="margin:0 0 8px;color:#111827;">Cricket Scoreboard</h2>
            <p style="color:#4b5563;font-size:14px;">Use this verification code to ${actionLabel}:</p>
            <div style="margin:20px 0;padding:16px;background:#f3f4f6;border-radius:10px;text-align:center;font-size:32px;font-weight:800;letter-spacing:8px;color:#15803d;">
              ${otp}
            </div>
            <p style="color:#6b7280;font-size:12px;">Expires in 10 minutes. If you didn't request this, you can safely ignore this email.</p>
          </div>
        `,
      });

      return res.status(200).json({
        sent: true,
        cooldownSeconds: Math.floor(RESEND_COOLDOWN_MS / 1000),
      });
    } catch (err) {
      console.error('sendEmailOtp error:', err);
      return res.status(500).json({
        error: err?.message || 'Failed to send verification code',
      });
    }
  });

/**
 * POST { email, otp, mode: 'login' | 'register', displayName? }
 * Verifies the 6-digit code, creates/marks the Firebase Auth user as verified,
 * and returns a signed customToken for `signInWithCustomToken`.
 */
exports.verifyEmailOtp = functions
  .region('us-central1')
  .https.onRequest(async (req, res) => {
    setCors(res);
    if (req.method === 'OPTIONS') return res.status(204).send('');
    if (req.method !== 'POST') {
      return res.status(405).json({ error: 'Method not allowed' });
    }

    try {
      const email = normalizeEmail(req.body?.email);
      const otp = String(req.body?.otp || '').trim();
      const mode = req.body?.mode === 'register' ? 'register' : 'login';
      const displayName = String(req.body?.displayName || '').trim();

      if (!EMAIL_RE.test(email) || !/^\d{6}$/.test(otp)) {
        return res.status(400).json({ error: 'Invalid email or 6-digit OTP' });
      }

      const ref = db.collection(OTP_COLLECTION).doc(docIdForEmail(email));
      const snap = await ref.get();
      if (!snap.exists) {
        return res.status(400).json({
          code: 'otp-not-found',
          error: 'No active verification code — please request a new code',
        });
      }

      const data = snap.data();
      if (data.mode && data.mode !== mode) {
        return res.status(400).json({
          code: 'mode-mismatch',
          error: 'Mode changed — please request a new verification code',
        });
      }
      const now = Date.now();
      if (now > (data.expiresAt || 0)) {
        await ref.delete();
        return res.status(410).json({
          code: 'otp-expired',
          error: 'Verification code expired — please request a new one',
        });
      }

      if ((data.attempts || 0) >= MAX_ATTEMPTS) {
        await ref.delete();
        return res.status(429).json({
          code: 'too-many-attempts',
          error: 'Too many invalid attempts — request a new code',
        });
      }

      const candidateHash = hashOtp(otp, data.salt, email);
      const expectedBuf = Buffer.from(data.otpHash, 'hex');
      const actualBuf = Buffer.from(candidateHash, 'hex');
      const match =
        expectedBuf.length === actualBuf.length &&
        crypto.timingSafeEqual(expectedBuf, actualBuf);

      if (!match) {
        const nextAttempts = (data.attempts || 0) + 1;
        if (nextAttempts >= MAX_ATTEMPTS) {
          await ref.delete();
          return res.status(429).json({
            code: 'too-many-attempts',
            error: 'Too many invalid attempts — request a new code',
          });
        }
        await ref.update({ attempts: nextAttempts });
        const left = MAX_ATTEMPTS - nextAttempts;
        return res.status(401).json({
          code: 'invalid-otp',
          error: `Incorrect code (${left} attempt${left === 1 ? '' : 's'} left)`,
        });
      }

      // Valid OTP -> consume immediately (single-use)
      await ref.delete();

      let user = await getUserOrNull(email);
      let isNewUser = false;

      if (mode === 'register') {
        if (user) {
          return res.status(409).json({
            code: 'email-already-in-use',
            error: 'Email already registered — sign in instead',
          });
        }
        user = await admin.auth().createUser({
          email,
          emailVerified: true,
          ...(displayName ? { displayName } : {}),
        });
        isNewUser = true;
      } else {
        if (!user) {
          return res.status(404).json({
            code: 'user-not-found',
            error: 'No account found with that email — register first',
          });
        }
        if (!user.emailVerified) {
          user = await admin.auth().updateUser(user.uid, { emailVerified: true });
        }
      }

      const customToken = await admin.auth().createCustomToken(user.uid);
      return res.status(200).json({
        customToken,
        email: user.email,
        isNewUser,
      });
    } catch (err) {
      console.error('verifyEmailOtp error:', err);
      return res.status(500).json({
        error: err?.message || 'Failed to verify OTP code',
      });
    }
  });
