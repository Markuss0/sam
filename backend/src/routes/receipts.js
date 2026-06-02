import { createHash } from 'node:crypto';

import { Router } from 'express';
import { z } from 'zod';

import { withTransaction } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import { ApiError } from '../middleware/error.js';
import { applyStamp } from '../services/stampCards.js';
import { normalizeName } from '../utils/normalize.js';

export const receiptsRouter = Router();

const receiptSchema = z.object({
  merchantId: z.string().uuid().optional(),
  merchantSlug: z.string().min(1).optional(),
  billNumber: z.string().min(1).optional(),
  rawText: z.string().min(1),
  total: z.number().nonnegative().optional(),
  scannedAt: z.string().datetime().optional(),
  items: z.array(
    z.object({
      name: z.string().min(1),
      quantity: z.coerce.number().int().positive().default(1),
      unitPrice: z.coerce.number().nonnegative().optional(),
      totalPrice: z.coerce.number().nonnegative().optional(),
    }),
  ).default([]),
});

receiptsRouter.use(requireAuth);

receiptsRouter.post('/', async (req, res, next) => {
  try {
    const body = receiptSchema.parse(req.body);
    const result = await withTransaction(async (client) => {
      const merchant = await findMerchant(client, body);
      const receiptHash = hashReceipt(req.user.id, body, merchant?.id);

      const duplicate = await client.query(
        'SELECT id, created_at FROM receipts WHERE user_id = $1 AND receipt_hash = $2',
        [req.user.id, receiptHash],
      );
      if (duplicate.rowCount > 0) {
        return {
          duplicate: true,
          duplicateOf: duplicate.rows[0],
          stampResults: [],
        };
      }

      const receiptResult = await client.query(
        `
          INSERT INTO receipts (
            user_id, merchant_id, receipt_hash, bill_number, raw_text, total, scanned_at
          )
          VALUES ($1, $2, $3, $4, $5, $6, $7)
          RETURNING id, receipt_hash, bill_number, total, scanned_at, created_at
        `,
        [
          req.user.id,
          merchant?.id ?? null,
          receiptHash,
          body.billNumber ?? null,
          body.rawText,
          body.total ?? null,
          body.scannedAt ?? null,
        ],
      );

      const receipt = receiptResult.rows[0];
      const stampResults = [];

      for (const item of body.items) {
        const matchedProduct = merchant
          ? await findMatchingProduct(client, merchant.id, item.name)
          : null;

        await client.query(
          `
            INSERT INTO receipt_items (
              receipt_id, matched_product_id, name, quantity, unit_price, total_price
            )
            VALUES ($1, $2, $3, $4, $5, $6)
          `,
          [
            receipt.id,
            matchedProduct?.id ?? null,
            item.name,
            item.quantity,
            item.unitPrice ?? null,
            item.totalPrice ?? null,
          ],
        );

        if (matchedProduct) {
          const stampResult = await applyStamp({
            client,
            userId: req.user.id,
            merchantId: merchant.id,
            productId: matchedProduct.id,
            sourceType: 'receipt',
            sourceId: receipt.id,
            amount: item.quantity,
          });
          stampResults.push({
            itemName: item.name,
            quantity: item.quantity,
            stampCard: stampResult.card,
          });
        }
      }

      return {
        duplicate: false,
        receipt,
        stampResults,
      };
    });

    res.status(result.duplicate ? 200 : 201).json(result);
  } catch (error) {
    next(error);
  }
});

async function findMerchant(client, body) {
  if (!body.merchantId && !body.merchantSlug) {
    return null;
  }

  const result = await client.query(
    `
      SELECT id, slug, name
      FROM merchants
      WHERE ($1::uuid IS NOT NULL AND id = $1::uuid)
        OR ($2::text IS NOT NULL AND slug = $2)
      LIMIT 1
    `,
    [body.merchantId ?? null, body.merchantSlug ?? null],
  );
  if (result.rowCount === 0) {
    throw new ApiError(404, 'Haendler fuer Rechnung nicht gefunden.');
  }
  return result.rows[0];
}

async function findMatchingProduct(client, merchantId, itemName) {
  const result = await client.query(
    `
      SELECT id, slug, name
      FROM products
      WHERE merchant_id = $1
        AND active = true
        AND regexp_replace(lower(name), '[^a-z0-9]', '', 'g') = $2
      LIMIT 1
    `,
    [merchantId, normalizeName(itemName)],
  );
  return result.rows[0] ?? null;
}

function hashReceipt(userId, body, merchantId) {
  const hash = createHash('sha256');
  hash.update(userId);
  hash.update('|');
  hash.update(merchantId ?? body.merchantSlug ?? '');
  hash.update('|');
  hash.update(body.billNumber ?? '');
  hash.update('|');
  hash.update(String(body.total ?? ''));
  hash.update('|');
  hash.update(body.rawText.replace(/\s+/g, ' ').trim().toLowerCase());
  return hash.digest('hex');
}
