import { Router } from 'express';

import { pool, withTransaction } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import { ApiError } from '../middleware/error.js';
import { getStampCards, stampCardFromRow } from '../services/stampCards.js';

export const stampCardsRouter = Router();

stampCardsRouter.use(requireAuth);

stampCardsRouter.get('/', async (req, res, next) => {
  try {
    const cards = await getStampCards(pool, req.user.id);
    res.json({ stampCards: cards });
  } catch (error) {
    next(error);
  }
});

stampCardsRouter.post('/:id/redeem', async (req, res, next) => {
  try {
    const card = await withTransaction(async (client) => {
      const result = await client.query(
        `
          UPDATE stamp_cards
          SET status = 'redeemed', updated_at = now()
          WHERE id = $1 AND user_id = $2 AND status = 'complete'
          RETURNING
            id, stamp_count, stamp_goal, status, created_at, updated_at,
            merchant_id, product_id
        `,
        [req.params.id, req.user.id],
      );

      if (result.rowCount === 0) {
        throw new ApiError(404, 'Volle Stempelkarte nicht gefunden.');
      }

      const enriched = await client.query(
        `
          SELECT
            sc.id, sc.stamp_count, sc.stamp_goal, sc.status, sc.created_at, sc.updated_at,
            m.id AS merchant_id, m.slug AS merchant_slug, m.name AS merchant_name,
            p.id AS product_id, p.slug AS product_slug, p.name AS product_name,
            p.stamp_nfc_enabled AS product_stamp_nfc_enabled,
            p.stamp_receipts_enabled AS product_stamp_receipts_enabled
          FROM stamp_cards sc
          JOIN merchants m ON m.id = sc.merchant_id
          JOIN products p ON p.id = sc.product_id
          WHERE sc.id = $1
        `,
        [result.rows[0].id],
      );
      return stampCardFromRow(enriched.rows[0]);
    });

    res.json({ stampCard: card });
  } catch (error) {
    next(error);
  }
});
