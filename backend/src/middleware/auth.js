import jwt from 'jsonwebtoken';

import { env } from '../config/env.js';
import { pool } from '../db/pool.js';
import { ApiError } from './error.js';

export async function requireAuth(req, res, next) {
  try {
    const header = req.get('authorization') ?? '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : null;
    if (!token) {
      throw new ApiError(401, 'Anmeldung erforderlich.');
    }

    const payload = jwt.verify(token, env.JWT_SECRET);
    const result = await pool.query(
      'SELECT id, email, display_name, status, created_at FROM users WHERE id = $1',
      [payload.sub],
    );
    if (result.rowCount === 0) {
      throw new ApiError(401, 'Ungueltiger Benutzer-Token.');
    }

    if (result.rows[0].status !== 'active') {
      throw new ApiError(403, 'Benutzerkonto ist deaktiviert.');
    }

    req.user = result.rows[0];
    next();
  } catch (error) {
    if (error instanceof ApiError) {
      next(error);
      return;
    }
    next(new ApiError(401, 'Ungueltiger Authentifizierungs-Token.'));
  }
}
