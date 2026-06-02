import { Router } from 'express';
import { z } from 'zod';

import { withTransaction } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import { ApiError } from '../middleware/error.js';
import { validateNfcUserEligibility } from '../services/nfcEligibility.js';
import { validateNfcScan } from '../services/nfcTags.js';
import { applyStamp } from '../services/stampCards.js';

export const nfcRouter = Router();

const scanSchema = z.object({
  payload: z.string().min(1),
});

nfcRouter.use(requireAuth);

nfcRouter.post('/scan', async (req, res, next) => {
  try {
    const body = scanSchema.parse(req.body);
    const result = await withTransaction(async (client) => {
      const validation = await validateNfcScan(client, body.payload);

      if (validation.tokenKey && validation.tag?.id) {
        const duplicate = await client.query(
          `
            SELECT id
            FROM nfc_scan_logs
            WHERE user_id = $1 AND nfc_tag_id = $2 AND nonce = $3 AND status = 'accepted'
          `,
          [req.user.id, validation.tag.id, validation.tokenKey],
        );
        if (duplicate.rowCount > 0) {
          await logScan(client, {
            userId: req.user.id,
            tagId: validation.tag.id,
            payload: body.payload,
            scanToken: validation.tokenKey,
            status: 'rejected',
            reason: 'Duplicate NFC token.',
          });
          throw new ApiError(409, 'NFC-Code wurde bereits verwendet.');
        }
      }

      const scanLog = await logScan(client, {
        userId: req.user.id,
        tagId: validation.tag?.id ?? null,
        payload: body.payload,
        scanToken: validation.tokenKey ?? null,
        status: 'accepted',
        reason: validation.reason,
      });

      await validateNfcUserEligibility({
        client,
        userId: req.user.id,
        productId: validation.product.id,
      });

      const stampResult = await applyStamp({
        client,
        userId: req.user.id,
        merchantId: validation.merchant.id,
        productId: validation.product.id,
        sourceType: 'nfc',
        sourceId: scanLog.id,
        amount: 1,
      });

      return {
        nfcTag: validation.tag,
        merchant: validation.merchant,
        station: validation.station,
        product: validation.product,
        reward: validation.reward,
        scan: scanLog,
        stamp: stampResult.stamp,
        stampCard: stampResult.card,
      };
    });

    res.status(201).json(result);
  } catch (error) {
    next(error);
  }
});

async function logScan(client, { userId, tagId, payload, scanToken, status, reason }) {
  const result = await client.query(
    `
      INSERT INTO nfc_scan_logs (user_id, nfc_tag_id, payload, nonce, status, reason)
      VALUES ($1, $2, $3, $4, $5, $6)
      RETURNING id, status, reason, nonce, created_at
    `,
    [userId, tagId, payload, scanToken, status, reason],
  );
  return result.rows[0];
}
