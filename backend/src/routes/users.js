import { Router } from 'express';

import { requireAuth } from '../middleware/auth.js';

export const usersRouter = Router();

usersRouter.get('/me', requireAuth, (req, res) => {
  res.json({
    user: {
      id: req.user.id,
      email: req.user.email,
      displayName: req.user.display_name,
      createdAt: req.user.created_at,
    },
  });
});
