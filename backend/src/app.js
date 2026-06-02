import cors from 'cors';
import express from 'express';
import helmet from 'helmet';
import morgan from 'morgan';

import { env } from './config/env.js';
import { pool } from './db/pool.js';
import { errorHandler, notFoundHandler } from './middleware/error.js';
import { authRouter } from './routes/auth.js';
import { merchantsRouter } from './routes/merchants.js';
import { nfcRouter } from './routes/nfc.js';
import { receiptsRouter } from './routes/receipts.js';
import { stampCardsRouter } from './routes/stampCards.js';
import { usersRouter } from './routes/users.js';

export function createApp() {
  const app = express();

  app.use(helmet());
  app.use(cors({ origin: env.CORS_ORIGIN === '*' ? true : env.CORS_ORIGIN }));
  app.use(express.json({ limit: '1mb' }));
  app.use(morgan('dev'));

  app.get('/health', async (req, res, next) => {
    try {
      const result = await pool.query('SELECT now() AS now');
      res.json({ ok: true, databaseTime: result.rows[0].now });
    } catch (error) {
      next(error);
    }
  });

  app.use('/auth', authRouter);
  app.use('/users', usersRouter);
  app.use('/merchants', merchantsRouter);
  app.use('/stamp-cards', stampCardsRouter);
  app.use('/nfc', nfcRouter);
  app.use('/receipts', receiptsRouter);

  app.use(notFoundHandler);
  app.use(errorHandler);

  return app;
}
