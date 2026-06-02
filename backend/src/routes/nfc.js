import { createHmac, timingSafeEqual } from 'node:crypto';

import { Router } from 'express';
import { z } from 'zod';

import { withTransaction } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import { ApiError } from '../middleware/error.js';
import { applyStamp } from '../services/stampCards.js';
import { normalizeName, slugify } from '../utils/normalize.js';

export const nfcRouter = Router();

const scanSchema = z.object({
  payload: z.string().min(1),
});

nfcRouter.use(requireAuth);

nfcRouter.post('/scan', async (req, res, next) => {
  try {
    const body = scanSchema.parse(req.body);
    const result = await withTransaction(async (client) => {
      const parsed = parsePayload(body.payload);
      const validation = parsed.tagUid
        ? await validateSecureTag(client, parsed)
        : await validateLegacyPayload(client, parsed);

      if (parsed.nonce && validation.tag?.id) {
        const duplicate = await client.query(
          `
            SELECT id
            FROM nfc_scan_logs
            WHERE user_id = $1 AND nfc_tag_id = $2 AND nonce = $3 AND status = 'accepted'
          `,
          [req.user.id, validation.tag.id, parsed.nonce],
        );
        if (duplicate.rowCount > 0) {
          await logScan(client, {
            userId: req.user.id,
            tagId: validation.tag.id,
            payload: body.payload,
            nonce: parsed.nonce,
            status: 'rejected',
            reason: 'Duplicate NFC nonce.',
          });
          throw new ApiError(409, 'NFC-Scan wurde bereits verwendet.');
        }
      }

      const scanLog = await logScan(client, {
        userId: req.user.id,
        tagId: validation.tag?.id ?? null,
        payload: body.payload,
        nonce: parsed.nonce ?? null,
        status: 'accepted',
        reason: validation.reason,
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

function parsePayload(payload) {
  const uri = URL.canParse(payload) ? new URL(payload) : null;
  if (uri) {
    return {
      raw: payload,
      tagUid: uri.searchParams.get('tag') ?? uri.searchParams.get('tag_uid'),
      nonce: uri.searchParams.get('nonce'),
      signature: uri.searchParams.get('sig') ?? uri.searchParams.get('signature'),
      merchantHint: uri.searchParams.get('merchant'),
      productHint: uri.searchParams.get('product'),
    };
  }

  const legacyParts = payload.split('%');
  if (legacyParts.length >= 2) {
    return {
      raw: payload,
      legacy: true,
      merchantHint: legacyParts[0].length > 3 ? legacyParts[0].slice(3) : legacyParts[0],
      productHint: legacyParts[1],
    };
  }

  return { raw: payload };
}

async function validateSecureTag(client, parsed) {
  const tagResult = await client.query(
    `
      SELECT
        nt.id, nt.tag_uid, nt.signature_secret, nt.signature_required,
        nt.active, nt.expires_at,
        m.id AS merchant_id, m.slug AS merchant_slug, m.name AS merchant_name,
        p.id AS product_id, p.slug AS product_slug, p.name AS product_name
      FROM nfc_tags nt
      JOIN merchants m ON m.id = nt.merchant_id
      JOIN products p ON p.id = nt.product_id
      WHERE nt.tag_uid = $1
    `,
    [parsed.tagUid],
  );
  if (tagResult.rowCount === 0) {
    throw new ApiError(404, 'NFC-Tag ist nicht registriert.');
  }

  const tag = tagResult.rows[0];
  if (!tag.active || (tag.expires_at && new Date(tag.expires_at) < new Date())) {
    throw new ApiError(403, 'NFC-Tag ist nicht aktiv.');
  }

  if (tag.signature_required) {
    if (!parsed.nonce || !parsed.signature || !tag.signature_secret) {
      throw new ApiError(400, 'Signierter NFC-Inhalt erforderlich.');
    }
    const expected = createHmac('sha256', tag.signature_secret)
      .update(`${parsed.tagUid}.${parsed.nonce}`)
      .digest('hex');
    if (!safeEqualHex(expected, parsed.signature)) {
      throw new ApiError(403, 'Ungueltige NFC-Signatur.');
    }
  }

  return {
    reason: tag.signature_required ? 'Signed NFC tag accepted.' : 'Demo NFC tag accepted.',
    tag: { id: tag.id, tagUid: tag.tag_uid },
    merchant: {
      id: tag.merchant_id,
      slug: tag.merchant_slug,
      name: tag.merchant_name,
    },
    product: {
      id: tag.product_id,
      slug: tag.product_slug,
      name: tag.product_name,
    },
  };
}

async function validateLegacyPayload(client, parsed) {
  if (!parsed.merchantHint || !parsed.productHint) {
    throw new ApiError(
      400,
      'NFC-Daten enthalten keinen Haendler oder kein Produkt.',
    );
  }

  const merchantSlug = slugify(parsed.merchantHint);
  const productName = normalizeName(parsed.productHint);
  const result = await client.query(
    `
      SELECT
        m.id AS merchant_id, m.slug AS merchant_slug, m.name AS merchant_name,
        p.id AS product_id, p.slug AS product_slug, p.name AS product_name
      FROM merchants m
      JOIN products p ON p.merchant_id = m.id
      WHERE (m.slug = $1 OR regexp_replace(lower(m.name), '[^a-z0-9]', '', 'g') = $2)
        AND regexp_replace(lower(p.name), '[^a-z0-9]', '', 'g') = $3
        AND m.active = true
        AND p.active = true
      LIMIT 1
    `,
    [merchantSlug, normalizeName(parsed.merchantHint), productName],
  );

  if (result.rowCount === 0) {
    throw new ApiError(404, 'Haendler oder Produkt aus NFC-Daten nicht gefunden.');
  }

  const row = result.rows[0];
  return {
    reason: 'Legacy NFC payload accepted for demo.',
    tag: null,
    merchant: {
      id: row.merchant_id,
      slug: row.merchant_slug,
      name: row.merchant_name,
    },
    product: {
      id: row.product_id,
      slug: row.product_slug,
      name: row.product_name,
    },
  };
}

async function logScan(client, { userId, tagId, payload, nonce, status, reason }) {
  const result = await client.query(
    `
      INSERT INTO nfc_scan_logs (user_id, nfc_tag_id, payload, nonce, status, reason)
      VALUES ($1, $2, $3, $4, $5, $6)
      RETURNING id, status, reason, nonce, created_at
    `,
    [userId, tagId, payload, nonce, status, reason],
  );
  return result.rows[0];
}

function safeEqualHex(expected, actual) {
  if (!/^[a-f0-9]+$/i.test(actual)) {
    return false;
  }
  const a = Buffer.from(expected, 'hex');
  const b = Buffer.from(actual, 'hex');
  if (a.length !== b.length) {
    return false;
  }
  return timingSafeEqual(a, b);
}
