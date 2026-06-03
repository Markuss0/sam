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
  merchantSelectedManually: z.boolean().default(false),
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
      userEdited: z.boolean().default(false),
    }),
  ).default([]),
});

receiptsRouter.use(requireAuth);

receiptsRouter.post('/', async (req, res, next) => {
  try {
    const body = receiptSchema.parse(req.body);
    const result = await withTransaction(async (client) => {
      const merchant = await findMerchant(client, body);
      const ocrHash = hashOcrText(body.rawText);
      const receiptHash = buildReceiptHash({
        userId: req.user.id,
        body,
        merchantId: merchant?.id,
        ocrHash,
      });

      const duplicateRisk = await findDuplicateRisk(client, {
        userId: req.user.id,
        merchantId: merchant?.id ?? null,
        body,
        receiptHash,
        ocrHash,
      });
      if (duplicateRisk.duplicate) {
        return {
          duplicate: true,
          duplicateOf: duplicateRisk.receipt,
          duplicateRisk: duplicateRisk.risk,
          stampResults: [],
        };
      }

      const receiptResult = await client.query(
        `
          INSERT INTO receipts (
            user_id,
            merchant_id,
            receipt_hash,
            ocr_hash,
            bill_number,
            raw_text,
            total,
            scanned_at,
            merchant_selected_manually
          )
          VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
          RETURNING id, receipt_hash, ocr_hash, bill_number, total, scanned_at, merchant_selected_manually, created_at
        `,
        [
          req.user.id,
          merchant?.id ?? null,
          receiptHash,
          ocrHash,
          body.billNumber ?? null,
          body.rawText,
          body.total ?? null,
          body.scannedAt ?? null,
          body.merchantSelectedManually,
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
              receipt_id,
              matched_product_id,
              name,
              quantity,
              unit_price,
              total_price,
              user_edited
            )
            VALUES ($1, $2, $3, $4, $5, $6, $7)
          `,
          [
            receipt.id,
            matchedProduct?.id ?? null,
            item.name,
            item.quantity,
            item.unitPrice ?? null,
            item.totalPrice ?? null,
            item.userEdited,
          ],
        );

        if (matchedProduct && canAwardAutomaticStamp(body, item)) {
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
        duplicateRisk: duplicateRisk.risk,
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

function canAwardAutomaticStamp(body, item) {
  return !body.merchantSelectedManually && !item.userEdited;
}

function buildReceiptHash({ userId, body, merchantId, ocrHash }) {
  const hash = createHash('sha256');
  hash.update(userId);
  hash.update('|');
  hash.update(merchantId ?? body.merchantSlug ?? '');
  hash.update('|');
  hash.update(normalizeBillNumber(body.billNumber));
  hash.update('|');
  hash.update(receiptDateKey(body.scannedAt));
  hash.update('|');
  hash.update(normalizeTotal(body.total));
  hash.update('|');
  hash.update(ocrHash);
  return hash.digest('hex');
}

function hashOcrText(rawText) {
  return createHash('sha256').update(normalizeOcrText(rawText)).digest('hex');
}

async function findDuplicateRisk(
  client,
  { userId, merchantId, body, receiptHash, ocrHash },
) {
  const candidatesResult = await client.query(
    `
      SELECT id, receipt_hash, ocr_hash, merchant_id, bill_number, total, scanned_at, created_at
      FROM receipts
      WHERE user_id = $1
        AND (
          receipt_hash = $2
          OR ocr_hash = $3
          OR ($4::uuid IS NOT NULL AND merchant_id = $4::uuid)
          OR ($4::uuid IS NULL AND merchant_id IS NULL)
        )
      ORDER BY created_at DESC
      LIMIT 100
    `,
    [userId, receiptHash, ocrHash, merchantId],
  );

  let best = {
    score: 0,
    reasons: [],
    checkedFields: duplicateCheckFields(body, merchantId, ocrHash),
  };
  let duplicateReceipt = null;

  for (const receipt of candidatesResult.rows) {
    const risk = scoreDuplicateRisk(receipt, {
      merchantId,
      body,
      receiptHash,
      ocrHash,
    });
    if (risk.score > best.score) {
      best = risk;
      duplicateReceipt = receipt;
    }
  }

  return {
    duplicate: best.score >= 80,
    receipt: duplicateReceipt,
    risk: best,
  };
}

function scoreDuplicateRisk(receipt, { merchantId, body, receiptHash, ocrHash }) {
  const reasons = [];
  if (receipt.receipt_hash === receiptHash) {
    reasons.push('receipt_hash');
    return {
      score: 100,
      reasons,
      checkedFields: duplicateCheckFields(body, merchantId, ocrHash),
    };
  }

  if (receipt.ocr_hash === ocrHash) {
    reasons.push('ocr_hash');
  }

  const sameMerchant = nullableEqual(receipt.merchant_id, merchantId);
  if (sameMerchant) {
    reasons.push('merchant');
  }

  const billNumber = normalizeBillNumber(body.billNumber);
  const sameBillNumber =
    billNumber !== '' && normalizeBillNumber(receipt.bill_number) === billNumber;
  if (sameBillNumber) {
    reasons.push('bill_number');
  }

  const total = normalizeTotal(body.total);
  const sameTotal =
    total !== '' && normalizeTotal(receipt.total) === total;
  if (sameTotal) {
    reasons.push('total');
  }

  const timeRisk = scoreReceiptTime(receipt.scanned_at, body.scannedAt);
  if (timeRisk.reason) {
    reasons.push(timeRisk.reason);
  }

  let score = 0;
  if (receipt.ocr_hash === ocrHash) {
    score = 95;
  } else {
    if (sameMerchant) {
      score += 25;
    }
    if (sameBillNumber) {
      score += 35;
    }
    if (sameTotal) {
      score += 20;
    }
    score += timeRisk.score;
  }

  return {
    score: Math.min(score, 100),
    reasons,
    checkedFields: duplicateCheckFields(body, merchantId, ocrHash),
  };
}

function scoreReceiptTime(existingScannedAt, incomingScannedAt) {
  const existing = parseDate(existingScannedAt);
  const incoming = parseDate(incomingScannedAt);
  if (!existing || !incoming) {
    return { score: 0, reason: null };
  }

  const differenceMs = Math.abs(existing.getTime() - incoming.getTime());
  if (differenceMs <= 6 * 60 * 60 * 1000) {
    return { score: 20, reason: 'date_time_6h' };
  }

  if (existing.toISOString().slice(0, 10) === incoming.toISOString().slice(0, 10)) {
    return { score: 12, reason: 'date_time_day' };
  }

  return { score: 0, reason: null };
}

function duplicateCheckFields(body, merchantId, ocrHash) {
  return {
    merchantId,
    billNumber: body.billNumber ?? null,
    scannedAt: body.scannedAt ?? null,
    total: body.total ?? null,
    ocrHash,
  };
}

function normalizeOcrText(rawText) {
  return rawText.replace(/\s+/g, ' ').trim().toLowerCase();
}

function normalizeBillNumber(value) {
  return String(value ?? '').toLowerCase().replace(/[^a-z0-9]/g, '');
}

function normalizeTotal(value) {
  if (value === null || value === undefined || value === '') {
    return '';
  }
  const number = Number(value);
  if (!Number.isFinite(number)) {
    return '';
  }
  return String(Math.round(number * 100));
}

function receiptDateKey(value) {
  const date = parseDate(value);
  return date ? date.toISOString().slice(0, 16) : '';
}

function parseDate(value) {
  if (!value) {
    return null;
  }
  const date = value instanceof Date ? value : new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

function nullableEqual(a, b) {
  return (a ?? null) === (b ?? null);
}
