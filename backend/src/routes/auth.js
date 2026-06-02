import bcrypt from 'bcryptjs';
import { Router } from 'express';
import jwt from 'jsonwebtoken';
import { z } from 'zod';

import { env } from '../config/env.js';
import { pool } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import { ApiError } from '../middleware/error.js';

export const authRouter = Router();

const registerSchema = z.object({
  email: z.string().email('Bitte eine gueltige E-Mail eingeben.'),
  password: z.string().min(8, 'Das Passwort muss mindestens 8 Zeichen lang sein.'),
  displayName: z.string().min(1, 'Bitte einen Namen eingeben.').max(80),
});

const loginSchema = z.object({
  email: z.string().email('Bitte eine gueltige E-Mail eingeben.'),
  password: z.string().min(1, 'Bitte ein Passwort eingeben.'),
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

function publicUser(user) {
  return {
    id: user.id,
    email: user.email,
    displayName: user.display_name,
    createdAt: user.created_at,
  };
}

authRouter.post('/register', async (req, res, next) => {
  try {
    const body = registerSchema.parse(req.body);
    const passwordHash = await bcrypt.hash(body.password, 12);
    const result = await pool.query(
      `
        INSERT INTO users (email, password_hash, display_name)
        VALUES ($1, $2, $3)
        RETURNING id, email, display_name, created_at
      `,
      [body.email.toLowerCase(), passwordHash, body.displayName],
    );
    const user = result.rows[0];
    res.status(201).json({ user: publicUser(user), token: signUser(user) });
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
      'SELECT id, email, password_hash, display_name, created_at FROM users WHERE email = $1',
      [body.email.toLowerCase()],
    );
    if (result.rowCount === 0) {
      throw new ApiError(401, 'E-Mail oder Passwort ist falsch.');
    }

    const user = result.rows[0];
    const valid = await bcrypt.compare(body.password, user.password_hash);
    if (!valid) {
      throw new ApiError(401, 'E-Mail oder Passwort ist falsch.');
    }

    res.json({ user: publicUser(user), token: signUser(user) });
  } catch (error) {
    next(error);
  }
});

authRouter.get('/me', requireAuth, (req, res) => {
  res.json({ user: publicUser(req.user) });
});
