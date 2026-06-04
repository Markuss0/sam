import { createHash } from 'node:crypto';

import { Router } from 'express';
import { z } from 'zod';

import { withTransaction } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import { ApiError } from '../middleware/error.js';
import { purgeExpiredReceipts } from '../services/receiptRetention.js';
import { applyStamp } from '../services/stampCards.js';
import { normalizeName } from '../utils/normalize.js';

export const receiptsRouter = Router();

const receiptSchema = z.object({
  merchantId: z.string().uuid().optional(),
  merchantSlug: z.string().min(1).optional(),
  merchantSelectedManually: z.boolean().default(false),
  qrPayload: z.string().trim().min(1).max(4096).optional(),
  qrFormat: z.string().trim().min(1).max(64).optional(),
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
      await purgeExpiredReceipts(client);

      const merchant = await findMerchant(client, body);
      const ocrHash = hashOcrText(body.rawText);
      const qrPayload = normalizeQrPayload(body.qrPayload);
      const qrHash = qrPayload ? hashQrPayload(qrPayload) : null;
      const qrFields = qrPayload ? parseReceiptQrPayload(qrPayload) : {};
      const ocrFields = extractReceiptFieldsFromOcr(body.rawText);
      const effectiveBody = receiptBodyWithTrustedFields(
        body,
        qrFields,
        ocrFields,
      );
      const fieldHash = buildReceiptFieldHash({
        userId: req.user.id,
        body: effectiveBody,
        merchantId: merchant?.id,
        qrHash,
      });
      const qrValidation = validateQrAgainstReceipt({
        body,
        merchant,
        qrFields,
        ocrFields,
      });
      const qrVerification = qrValidation;
      const receiptDateValidation = validateReceiptDate({
        qrFields,
        ocrFields,
      });
      const receiptHash = buildReceiptHash({
        userId: req.user.id,
        body: effectiveBody,
        merchantId: merchant?.id,
        ocrHash,
      });

      const duplicateRisk = await findDuplicateRisk(client, {
        userId: req.user.id,
        merchantId: merchant?.id ?? null,
        body: effectiveBody,
        receiptHash,
        ocrHash,
        fieldHash,
        qrHash,
        qrFields,
      });
      if (duplicateRisk.duplicate) {
        return {
          duplicate: true,
          duplicateOf: duplicateRisk.receipt,
          duplicateRisk: duplicateRisk.risk,
          qrVerification,
          receiptDateValidation,
          receiptStampingDisabled: merchant
            ? !merchant.stamp_receipts_enabled
            : false,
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
            field_hash,
            qr_hash,
            qr_format,
            qr_payload,
            qr_fields,
            qr_validation,
            receipt_date_validation,
            bill_number,
            raw_text,
            total,
            scanned_at,
            merchant_selected_manually
          )
          VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9::jsonb, $10::jsonb, $11::jsonb, $12, $13, $14, $15, $16)
          RETURNING id, receipt_hash, ocr_hash, field_hash, qr_hash, qr_format, qr_fields, qr_validation, receipt_date_validation, bill_number, total, scanned_at, merchant_selected_manually, created_at, expires_at
        `,
        [
          req.user.id,
          merchant?.id ?? null,
          receiptHash,
          ocrHash,
          fieldHash,
          qrHash,
          body.qrFormat ?? null,
          qrPayload,
          JSON.stringify(qrFields),
          JSON.stringify(qrValidation),
          JSON.stringify(receiptDateValidation),
          effectiveBody.billNumber ?? null,
          body.rawText,
          effectiveBody.total ?? null,
          effectiveBody.scannedAt ?? null,
          body.merchantSelectedManually,
        ],
      );

      const receipt = receiptResult.rows[0];
      const stampResults = [];
      let receiptStampingDisabled = merchant
        ? !merchant.stamp_receipts_enabled
        : false;

      for (const item of body.items) {
        const matchedProduct = merchant
          ? await findMatchingProduct(client, merchant.id, item.name)
          : null;
        if (matchedProduct && !matchedProduct.stamp_receipts_enabled) {
          receiptStampingDisabled = true;
        }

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

        if (
          matchedProduct &&
          canAwardAutomaticStamp(
            body,
            item,
            qrValidation,
            receiptDateValidation,
            merchant,
            matchedProduct,
          )
        ) {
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
        qrVerification,
        receiptDateValidation,
        receiptStampingDisabled,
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
      SELECT id, slug, name, stamp_nfc_enabled, stamp_receipts_enabled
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
  const normalizedItemName = normalizeName(itemName);
  const result = await client.query(
    `
      WITH candidates AS (
        SELECT
          id,
          slug,
          name,
          stamp_nfc_enabled,
          stamp_receipts_enabled,
          regexp_replace(lower(name), '[^a-z0-9]', '', 'g') AS normalized_name
        FROM products
        WHERE merchant_id = $1
          AND active = true
      )
      SELECT id, slug, name, stamp_nfc_enabled, stamp_receipts_enabled
      FROM candidates
      WHERE normalized_name = $2
        OR (
          length(normalized_name) >= 4
          AND $2 LIKE '%' || normalized_name || '%'
        )
      ORDER BY
        CASE WHEN normalized_name = $2 THEN 0 ELSE 1 END,
        length(normalized_name) DESC
      LIMIT 1
    `,
    [merchantId, normalizedItemName],
  );
  return result.rows[0] ?? null;
}

function canAwardAutomaticStamp(
  body,
  item,
  qrValidation,
  receiptDateValidation,
  merchant,
  product,
) {
  return (
    merchant?.stamp_receipts_enabled === true &&
    product?.stamp_receipts_enabled === true &&
    !body.merchantSelectedManually &&
    !item.userEdited &&
    qrValidation.status !== 'mismatch' &&
    receiptDateValidation.eligibleForAutomaticStamp === true
  );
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

function buildReceiptFieldHash({ userId, body, merchantId, qrHash }) {
  if (qrHash) {
    return createHash('sha256')
      .update(`${userId}|qr|${qrHash}`)
      .digest('hex');
  }

  const billNumber = normalizeBillNumber(body.billNumber);
  const dateKey = receiptDateKey(body.scannedAt);
  const total = normalizeTotal(body.total);
  if (!merchantId || billNumber === '' || dateKey === '' || total === '') {
    return null;
  }

  const hash = createHash('sha256');
  hash.update(userId);
  hash.update('|');
  hash.update(merchantId);
  hash.update('|');
  hash.update(billNumber);
  hash.update('|');
  hash.update(dateKey);
  hash.update('|');
  hash.update(total);
  return hash.digest('hex');
}

function hashOcrText(rawText) {
  return createHash('sha256').update(normalizeOcrText(rawText)).digest('hex');
}

function hashQrPayload(payload) {
  return createHash('sha256').update(normalizeQrPayload(payload)).digest('hex');
}

function normalizeQrPayload(payload) {
  const normalized = String(payload ?? '').replace(/\s+/g, ' ').trim();
  return normalized === '' ? null : normalized;
}

function receiptBodyWithTrustedFields(body, qrFields, ocrFields) {
  return {
    ...body,
    billNumber: qrFields.billNumber ?? body.billNumber,
    scannedAt: qrFields.scannedAt ?? ocrFields.scannedAt ?? null,
    total: qrFields.total ?? body.total,
  };
}

function parseReceiptQrPayload(payload) {
  const normalized = normalizeQrPayload(payload);
  if (!normalized) {
    return {};
  }

  if (normalized.startsWith('_R1-AT')) {
    return parseRksvPayload(normalized);
  }

  const jsonFields = parseJsonQrPayload(normalized);
  if (jsonFields) {
    return jsonFields;
  }

  const urlFields = parseUrlQrPayload(normalized);
  if (urlFields) {
    return urlFields;
  }

  const keyValueFields = parseKeyValueQrPayload(normalized);
  if (keyValueFields) {
    return keyValueFields;
  }

  return {
    type: 'raw',
    parsed: false,
  };
}

function parseJsonQrPayload(payload) {
  if (!payload.startsWith('{') && !payload.startsWith('[')) {
    return null;
  }

  try {
    const parsed = JSON.parse(payload);
    if (!parsed || Array.isArray(parsed) || typeof parsed !== 'object') {
      return null;
    }
    return fieldsFromObject(parsed, 'json');
  } catch {
    return null;
  }
}

function parseUrlQrPayload(payload) {
  try {
    const url = new URL(payload);
    const fields = {};
    for (const [key, value] of url.searchParams.entries()) {
      fields[key] = value;
    }
    if (Object.keys(fields).length === 0) {
      return null;
    }
    return fieldsFromObject(fields, 'url');
  } catch {
    return null;
  }
}

function parseKeyValueQrPayload(payload) {
  const fields = {};
  for (const part of payload.split(/[|;&\n]+/)) {
    const match = /^\s*([^:=]+)\s*[:=]\s*(.+?)\s*$/.exec(part);
    if (!match) {
      continue;
    }
    fields[match[1]] = match[2];
  }
  if (Object.keys(fields).length === 0) {
    return null;
  }
  return fieldsFromObject(fields, 'key_value');
}

function parseRksvPayload(payload) {
  const parts = payload.split('_').filter((part) => part !== '');
  const amountParts = parts.slice(4, 9);
  const amounts = amountParts
    .map((value) => parseMoney(value))
    .filter((value) => value !== null);
  const total =
    amounts.length === 0
      ? null
      : roundMoney(amounts.reduce((sum, value) => sum + value, 0));

  return {
    type: 'rksv',
    parsed: true,
    registerId: parts[1] ?? null,
    billNumber: parts[2] ?? null,
    scannedAt: parseReceiptDate(parts[3])?.toISOString() ?? null,
    total,
    certificateSerial: parts[10] ?? null,
    previousSignature: parts[11] ?? null,
    signature: parts[12] ?? null,
  };
}

function fieldsFromObject(source, type) {
  const normalized = new Map();
  for (const [key, value] of Object.entries(source)) {
    normalized.set(normalizeKey(key), value);
  }

  const dateValue = firstValue(normalized, [
    'datetime',
    'timestamp',
    'time',
    'date',
    'datum',
    'belegdatum',
  ]);
  const separateDate = firstValue(normalized, ['date', 'datum', 'belegdatum']);
  const separateTime = firstValue(normalized, ['time', 'zeit', 'uhrzeit']);
  const scannedAt =
    parseReceiptDate(dateValue)?.toISOString() ??
    parseReceiptDate(`${separateDate ?? ''} ${separateTime ?? ''}`)
      ?.toISOString() ??
    null;

  return {
    type,
    parsed: true,
    merchantId:
      firstValue(normalized, ['merchantid', 'merchant', 'haendlerid']) ?? null,
    registerId:
      firstValue(normalized, ['registerid', 'register', 'kasse', 'kassenid']) ??
      null,
    billNumber:
      firstValue(normalized, [
        'billnumber',
        'billno',
        'bill',
        'belegnummer',
        'belegnr',
        'beleg',
        'bonnummer',
        'bonnr',
        'bon',
        'receiptnumber',
        'receiptno',
        'receipt',
        'invoicenumber',
        'invoiceno',
        'invoice',
        'rechnungsnummer',
        'rechnungsnr',
        'rechnung',
      ]) ?? null,
    scannedAt,
    total: parseMoney(
      firstValue(normalized, [
        'total',
        'summe',
        'gesamt',
        'gesamtbetrag',
        'amount',
        'betrag',
        'zahlbetrag',
      ]),
    ),
    signature:
      firstValue(normalized, ['signature', 'signatur', 'sig', 'token']) ?? null,
  };
}

function validateQrAgainstReceipt({ body, merchant, qrFields, ocrFields }) {
  if (!qrFields || Object.keys(qrFields).length === 0) {
    return { status: 'not_present', mismatches: [], checks: {} };
  }
  if (qrFields.parsed !== true) {
    return { status: 'payload_only', mismatches: [], checks: {} };
  }

  const mismatches = [];
  const checks = {};

  const bodyBillNumber = normalizeBillNumber(body.billNumber);
  const qrBillNumber = normalizeBillNumber(qrFields.billNumber);
  if (bodyBillNumber !== '' && qrBillNumber !== '') {
    checks.billNumber = bodyBillNumber === qrBillNumber;
    if (!checks.billNumber) {
      mismatches.push('bill_number');
    }
  }

  const bodyTotal = normalizeTotal(body.total);
  const qrTotal = normalizeTotal(qrFields.total);
  if (bodyTotal !== '' && qrTotal !== '') {
    checks.total = bodyTotal === qrTotal;
    if (!checks.total) {
      mismatches.push('total');
    }
  }

  const bodyDate = receiptDateKey(ocrFields.scannedAt);
  const qrDate = receiptDateKey(qrFields.scannedAt);
  if (bodyDate !== '' && qrDate !== '') {
    checks.scannedAt = bodyDate === qrDate;
    if (!checks.scannedAt) {
      mismatches.push('date_time');
    }
  }

  if (merchant && qrFields.merchantId) {
    checks.merchant = String(qrFields.merchantId) === merchant.id;
    if (!checks.merchant) {
      mismatches.push('merchant');
    }
  }

  return {
    status: mismatches.length === 0 ? 'matched' : 'mismatch',
    mismatches,
    checks,
  };
}

function extractReceiptFieldsFromOcr(rawText) {
  const dateCandidate = extractReceiptDateFromOcr(rawText);
  return {
    scannedAt: dateCandidate?.date.toISOString() ?? null,
    source: dateCandidate ? 'ocr' : null,
    matchedText: dateCandidate?.matchedText ?? null,
    confidence: dateCandidate?.confidence ?? 'missing',
  };
}

function extractReceiptDateFromOcr(rawText) {
  const lines = String(rawText ?? '').split(/\r?\n/);
  const candidates = [];
  const datePatterns = [
    /\b((?:[0-2]?\d|3[01])[./-](?:0?[1-9]|1[0-2])(?:[./-](?:(?:20)?\d{2}))?(?:\s+(?:[0-2]?\d):[0-5]\d(?::[0-5]\d)?)?)\b/g,
    /\b((?:20)\d{2}[-/.](?:0?[1-9]|1[0-2])[-/.](?:[0-2]?\d|3[01])(?:[ T]+(?:[0-2]?\d):[0-5]\d(?::[0-5]\d)?)?)\b/g,
  ];

  lines.forEach((line, lineIndex) => {
    for (const pattern of datePatterns) {
      pattern.lastIndex = 0;
      let match = pattern.exec(line);
      while (match) {
        const value = match[1];
        const nearbyText = [lines[lineIndex - 1], line, lines[lineIndex + 1]]
          .filter(Boolean)
          .join(' ');
        const nearbyTime = /\b([0-2]?\d:[0-5]\d(?::[0-5]\d)?)\b/.exec(
          nearbyText,
        )?.[1];
        const valueWithTime = /\b[0-2]?\d:[0-5]\d/.test(value)
          ? value
          : `${value}${nearbyTime ? ` ${nearbyTime}` : ''}`;
        const date = parseReceiptDate(valueWithTime);
        if (date) {
          const hasLabel =
            /\b(datum|date|zeit|time|beleg|bon|rechnung|receipt)\b/i.test(
              line,
            );
          const hasTime = /\b[0-2]?\d:[0-5]\d/.test(valueWithTime);
          candidates.push({
            date,
            matchedText: valueWithTime,
            confidence: hasLabel || hasTime ? 'high' : 'medium',
            score: (hasLabel ? 2 : 0) + (hasTime ? 2 : 0),
            lineIndex,
          });
        }
        match = pattern.exec(line);
      }
    }
  });

  if (candidates.length === 0) {
    return null;
  }

  candidates.sort((a, b) => {
    if (b.score !== a.score) {
      return b.score - a.score;
    }
    if (b.date.getTime() !== a.date.getTime()) {
      return b.date.getTime() - a.date.getTime();
    }
    return a.lineIndex - b.lineIndex;
  });

  return candidates[0];
}

function validateReceiptDate({ qrFields, ocrFields, now = new Date() }) {
  const maxAgeMs = 24 * 60 * 60 * 1000;
  const futureToleranceMs = 10 * 60 * 1000;
  const qrDate = parseDate(qrFields.scannedAt);
  const ocrDate = parseDate(ocrFields.scannedAt);
  const selectedDate = qrDate ?? ocrDate;
  const source = qrDate ? 'qr' : ocrDate ? 'ocr' : null;
  const base = {
    source,
    qrDate: qrDate?.toISOString() ?? null,
    ocrDate: ocrDate?.toISOString() ?? null,
    receiptDate: selectedDate?.toISOString() ?? null,
    maxAgeHours: 24,
    futureToleranceMinutes: 10,
  };

  if (!selectedDate) {
    return {
      ...base,
      status: 'missing',
      reason: 'receipt_date_missing',
      eligibleForAutomaticStamp: false,
    };
  }

  if (
    qrDate &&
    ocrDate &&
    receiptDateKey(qrDate) !== receiptDateKey(ocrDate)
  ) {
    return {
      ...base,
      status: 'mismatch',
      reason: 'qr_ocr_date_mismatch',
      eligibleForAutomaticStamp: false,
    };
  }

  const ageMs = now.getTime() - selectedDate.getTime();
  if (ageMs > maxAgeMs) {
    return {
      ...base,
      status: 'too_old',
      reason: 'receipt_date_older_than_24h',
      eligibleForAutomaticStamp: false,
    };
  }

  if (ageMs < -futureToleranceMs) {
    return {
      ...base,
      status: 'future',
      reason: 'receipt_date_in_future',
      eligibleForAutomaticStamp: false,
    };
  }

  return {
    ...base,
    status: 'valid',
    reason: null,
    eligibleForAutomaticStamp: true,
  };
}

function firstValue(values, keys) {
  for (const key of keys) {
    const value = values.get(key);
    if (value !== undefined && value !== null && String(value).trim() !== '') {
      return String(value).trim();
    }
  }
  return null;
}

async function findDuplicateRisk(
  client,
  { userId, merchantId, body, receiptHash, ocrHash, fieldHash, qrHash, qrFields },
) {
  const candidatesResult = await client.query(
    `
      SELECT id, receipt_hash, ocr_hash, field_hash, qr_hash, merchant_id, bill_number, total, scanned_at, created_at
      FROM receipts
      WHERE user_id = $1
        AND (
          receipt_hash = $2
          OR ocr_hash = $3
          OR ($4::text IS NOT NULL AND field_hash = $4)
          OR ($5::text IS NOT NULL AND qr_hash = $5)
          OR ($6::uuid IS NOT NULL AND merchant_id = $6::uuid)
          OR ($6::uuid IS NULL AND merchant_id IS NULL)
        )
      ORDER BY created_at DESC
      LIMIT 100
    `,
    [userId, receiptHash, ocrHash, fieldHash, qrHash, merchantId],
  );

  let best = {
    score: 0,
    reasons: [],
    checkedFields: duplicateCheckFields(body, merchantId, ocrHash, {
      fieldHash,
      qrHash,
      qrFields,
    }),
  };
  let duplicateReceipt = null;

  for (const receipt of candidatesResult.rows) {
    const risk = scoreDuplicateRisk(receipt, {
      merchantId,
      body,
      receiptHash,
      ocrHash,
      fieldHash,
      qrHash,
      qrFields,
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

function scoreDuplicateRisk(
  receipt,
  { merchantId, body, receiptHash, ocrHash, fieldHash, qrHash, qrFields },
) {
  const reasons = [];
  if (receipt.receipt_hash === receiptHash) {
    reasons.push('receipt_hash');
    return {
      score: 100,
      reasons,
      checkedFields: duplicateCheckFields(body, merchantId, ocrHash, {
        fieldHash,
        qrHash,
        qrFields,
      }),
    };
  }

  if (qrHash && receipt.qr_hash === qrHash) {
    reasons.push('qr_hash');
    return {
      score: 100,
      reasons,
      checkedFields: duplicateCheckFields(body, merchantId, ocrHash, {
        fieldHash,
        qrHash,
        qrFields,
      }),
    };
  }

  if (fieldHash && receipt.field_hash === fieldHash) {
    reasons.push('field_hash');
    return {
      score: 100,
      reasons,
      checkedFields: duplicateCheckFields(body, merchantId, ocrHash, {
        fieldHash,
        qrHash,
        qrFields,
      }),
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
    checkedFields: duplicateCheckFields(body, merchantId, ocrHash, {
      fieldHash,
      qrHash,
      qrFields,
    }),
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

function duplicateCheckFields(
  body,
  merchantId,
  ocrHash,
  { fieldHash = null, qrHash = null, qrFields = {} } = {},
) {
  return {
    merchantId,
    billNumber: body.billNumber ?? null,
    scannedAt: body.scannedAt ?? null,
    total: body.total ?? null,
    ocrHash,
    fieldHash,
    qrHash,
    qrFields,
  };
}

function normalizeKey(value) {
  return String(value ?? '')
    .toLowerCase()
    .replace(/ä/g, 'ae')
    .replace(/ö/g, 'oe')
    .replace(/ü/g, 'ue')
    .replace(/ß/g, 'ss')
    .replace(/[^a-z0-9]/g, '');
}

function parseMoney(value) {
  if (value === null || value === undefined || value === '') {
    return null;
  }
  let normalized = String(value).trim();
  const lastComma = normalized.lastIndexOf(',');
  const lastDot = normalized.lastIndexOf('.');

  if (lastComma >= 0 && lastDot >= 0) {
    const decimalIndex = Math.max(lastComma, lastDot);
    const whole = normalized.slice(0, decimalIndex).replace(/[,.]/g, '');
    const cents = normalized.slice(decimalIndex + 1);
    normalized = `${whole}.${cents}`;
  } else if (lastComma >= 0) {
    normalized = normalized.replace(/\./g, '').replace(',', '.');
  } else {
    normalized = normalized.replace(/,/g, '');
  }

  const number = Number(normalized);
  return Number.isFinite(number) ? roundMoney(number) : null;
}

function roundMoney(value) {
  return Math.round(value * 100) / 100;
}

function parseReceiptDate(value) {
  if (!value) {
    return null;
  }

  const text = String(value).trim();
  const austrianMatch =
    /\b([0-2]?\d|3[01])[./-](0?[1-9]|1[0-2])(?:[./-]((?:20)?\d{2}))?(?:\s+([0-2]?\d):([0-5]\d)(?::([0-5]\d))?)?\b/.exec(
      text,
    );
  if (austrianMatch) {
    let year = Number(austrianMatch[3] ?? new Date().getFullYear());
    if (year < 100) {
      year += 2000;
    }
    const date = new Date(
      year,
      Number(austrianMatch[2]) - 1,
      Number(austrianMatch[1]),
      Number(austrianMatch[4] ?? 0),
      Number(austrianMatch[5] ?? 0),
      Number(austrianMatch[6] ?? 0),
    );
    return Number.isNaN(date.getTime()) ? null : date;
  }

  return parseDate(text);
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
