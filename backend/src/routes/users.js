import { Router } from 'express';

import { pool } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import { ensureUserProfile } from '../services/userProfiles.js';

export const usersRouter = Router();

usersRouter.get('/me', requireAuth, async (req, res, next) => {
  try {
    const profile = await ensureUserProfile(pool, req.user);
    res.json({
      user: {
        id: req.user.id,
        email: req.user.email,
        displayName: profile.displayName,
        status: req.user.status,
        createdAt: req.user.created_at,
        profile,
      },
    });
  } catch (error) {
    next(error);
  }
});
