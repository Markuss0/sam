import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { OAuth2Client } from 'google-auth-library';
import jwt from 'jsonwebtoken';
import { z } from 'zod';

import { env } from '../config/env.js';
import { pool, withTransaction } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import { ApiError } from '../middleware/error.js';
import { ensureUserProfile } from '../services/userProfiles.js';

export const authRouter = Router();
const googleOAuthClient = new OAuth2Client();

const registerSchema = z.object({
  email: z.string().email('Bitte eine gueltige E-Mail eingeben.'),
  password: z.string().min(8, 'Das Passwort muss mindestens 8 Zeichen lang sein.'),
  displayName: z.string().min(1, 'Bitte einen Namen eingeben.').max(80),
});

const loginSchema = z.object({
  email: z.string().email('Bitte eine gueltige E-Mail eingeben.'),
  password: z.string().min(1, 'Bitte ein Passwort eingeben.'),
});

const googleLoginSchema = z.object({
  idToken: z.string().min(1, 'Google-Token fehlt.'),
});

function signUser(user) {
  return jwt.sign(
    {
      email: user.email,
      displayName: user.display_name,
    },
    env.JWT_SECRET,
    {
      subject: user.id,
      expiresIn: env.JWT_EXPIRES_IN,
    },
  );
}

function publicUser(user, profile = null) {
  return {
    id: user.id,
    email: user.email,
    displayName: profile?.displayName ?? user.display_name,
    status: user.status,
    createdAt: user.created_at,
    profile,
  };
}

function assertUserCanAuthenticate(user) {
  if (user.status !== 'active') {
    throw new ApiError(403, 'Benutzerkonto ist deaktiviert.');
  }
}

function googleClientIds() {
  return env.GOOGLE_CLIENT_IDS.split(',')
    .map((value) => value.trim())
    .filter(Boolean);
}

async function verifyGoogleIdToken(idToken) {
  const audiences = googleClientIds();
  if (audiences.length === 0) {
    throw new ApiError(503, 'Google Login ist noch nicht konfiguriert.');
  }

  try {
    const ticket = await googleOAuthClient.verifyIdToken({
      idToken,
      audience: audiences,
    });
    const payload = ticket.getPayload();
    if (!payload?.sub || !payload.email) {
      throw new ApiError(401, 'Google Login konnte nicht verifiziert werden.');
    }
    if (payload.email_verified !== true) {
      throw new ApiError(403, 'Google E-Mail ist nicht verifiziert.');
    }
    return payload;
  } catch (error) {
    if (error instanceof ApiError) {
      throw error;
    }
    throw new ApiError(401, 'Google Login konnte nicht verifiziert werden.');
  }
}

async function findOrCreateGoogleUser(client, profile) {
  const email = profile.email.toLowerCase();
  const displayName = profile.name?.trim() || email.split('@')[0];
  const existing = await client.query(
    `
      SELECT id, email, password_hash, google_sub, display_name, status, created_at
      FROM users
      WHERE google_sub = $1 OR email = $2
      ORDER BY CASE WHEN google_sub = $1 THEN 0 ELSE 1 END
    `,
    [profile.sub, email],
  );

  const googleUser = existing.rows.find((user) => user.google_sub === profile.sub);
  const emailUser = existing.rows.find((user) => user.email === email);
  if (googleUser && emailUser && googleUser.id !== emailUser.id) {
    throw new ApiError(
      409,
      'Dieses Google-Konto ist bereits mit einem anderen Benutzer verknuepft.',
    );
  }

  const user = googleUser ?? emailUser;
  if (user) {
    assertUserCanAuthenticate(user);
    if (!user.google_sub) {
      const linked = await client.query(
        `
          UPDATE users
          SET google_sub = $1, updated_at = now()
          WHERE id = $2
          RETURNING id, email, display_name, status, created_at
        `,
        [profile.sub, user.id],
      );
      return linked.rows[0];
    }
    return user;
  }

  const created = await client.query(
    `
      INSERT INTO users (email, password_hash, google_sub, display_name)
      VALUES ($1, NULL, $2, $3)
      RETURNING id, email, display_name, status, created_at
    `,
    [email, profile.sub, displayName],
  );
  return created.rows[0];
}

authRouter.post('/register', async (req, res, next) => {
  try {
    const body = registerSchema.parse(req.body);
    const passwordHash = await bcrypt.hash(body.password, 12);
    const { user, profile } = await withTransaction(async (client) => {
      const result = await client.query(
        `
          INSERT INTO users (email, password_hash, display_name)
          VALUES ($1, $2, $3)
          RETURNING id, email, display_name, status, created_at
        `,
        [body.email.toLowerCase(), passwordHash, body.displayName],
      );
      const user = result.rows[0];
      return {
        user,
        profile: await ensureUserProfile(client, user),
      };
    });

    res.status(201).json({
      user: publicUser(user, profile),
      token: signUser(user),
    });
  } catch (error) {
    if (error.code === '23505') {
      next(new ApiError(409, 'Diese E-Mail ist bereits registriert.'));
      return;
    }
    next(error);
  }
});

authRouter.post('/login', async (req, res, next) => {
  try {
    const body = loginSchema.parse(req.body);
    const result = await pool.query(
      'SELECT id, email, password_hash, display_name, status, created_at FROM users WHERE email = $1',
      [body.email.toLowerCase()],
    );
    if (result.rowCount === 0) {
      throw new ApiError(401, 'E-Mail oder Passwort ist falsch.');
    }

    const user = result.rows[0];
    assertUserCanAuthenticate(user);
    if (!user.password_hash) {
      throw new ApiError(401, 'E-Mail oder Passwort ist falsch.');
    }
    const valid = await bcrypt.compare(body.password, user.password_hash);
    if (!valid) {
      throw new ApiError(401, 'E-Mail oder Passwort ist falsch.');
    }

    const profile = await ensureUserProfile(pool, user);
    res.json({ user: publicUser(user, profile), token: signUser(user) });
  } catch (error) {
    next(error);
  }
});

authRouter.post('/google', async (req, res, next) => {
  try {
    const body = googleLoginSchema.parse(req.body);
    const googleProfile = await verifyGoogleIdToken(body.idToken);
    const { user, profile } = await withTransaction(async (client) => {
      const user = await findOrCreateGoogleUser(client, googleProfile);
      return {
        user,
        profile: await ensureUserProfile(client, user, {
          displayName: googleProfile.name,
          avatarUrl: googleProfile.picture,
        }),
      };
    });

    res.json({ user: publicUser(user, profile), token: signUser(user) });
  } catch (error) {
    next(error);
  }
});

authRouter.post('/session', requireAuth, async (req, res, next) => {
  try {
    const profile = await ensureUserProfile(pool, req.user);
    const header = req.get('authorization') ?? '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : null;
    res.json({ user: publicUser(req.user, profile), token });
  } catch (error) {
    next(error);
  }
});

authRouter.get('/me', requireAuth, async (req, res, next) => {
  try {
    const profile = await ensureUserProfile(pool, req.user);
    res.json({ user: publicUser(req.user, profile) });
  } catch (error) {
    next(error);
  }
});
