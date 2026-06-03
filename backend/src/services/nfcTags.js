import { createHash, createHmac, timingSafeEqual } from 'node:crypto';

import { ApiError } from '../middleware/error.js';
import { normalizeName } from '../utils/normalize.js';

const tagStatusMessages = {
  disabled: 'NFC-Tag ist deaktiviert.',
  expired: 'NFC-Tag ist abgelaufen.',
  reassigned: 'NFC-Tag wurde neu zugewiesen.',
};

export function parseNfcPayload(payload) {
  const uri = URL.canParse(payload) ? new URL(payload) : null;
  if (uri) {
    return {
      raw: payload,
      tagUid: uri.searchParams.get('tag') ?? uri.searchParams.get('tag_uid'),
      merchantHint: uri.searchParams.get('merchant') ?? uri.searchParams.get('merchant_id'),
      stationHint: uri.searchParams.get('station') ?? uri.searchParams.get('station_id'),
      productHint: uri.searchParams.get('product') ?? uri.searchParams.get('product_id'),
      rewardHint: uri.searchParams.get('reward') ?? uri.searchParams.get('reward_id'),
      nonce: uri.searchParams.get('nonce'),
      signature: uri.searchParams.get('sig') ?? uri.searchParams.get('signature'),
      rotatingCode: uri.searchParams.get('code') ?? uri.searchParams.get('rotating_code'),
    };
  }

  return { raw: payload };
}

export async function validateNfcScan(client, payload) {
  const parsed = parseNfcPayload(payload);
  if (!parsed.tagUid) {
    throw new ApiError(400, 'NFC-Daten enthalten keine Tag-ID.');
  }

  const tag = await findTag(client, parsed.tagUid);
  const effectiveStatus = await effectiveTagStatus(client, tag);
  if (effectiveStatus !== 'active') {
    throw new ApiError(403, tagStatusMessages[effectiveStatus], {
      tagUid: tag.tag_uid,
      status: effectiveStatus,
      reassignedToTagId: tag.reassigned_to_tag_id,
    });
  }

  if (!tag.merchant_active || !tag.product_active) {
    throw new ApiError(403, 'Haendler oder Produkt des NFC-Tags ist nicht aktiv.');
  }
  if (!tag.merchant_stamp_nfc_enabled) {
    throw new ApiError(403, 'Dieser Haendler vergibt keine NFC-Stempel.');
  }
  if (!tag.product_stamp_nfc_enabled) {
    throw new ApiError(403, 'Diese Stempelkarte akzeptiert keine NFC-Stempel.');
  }
  if (tag.station_id && !tag.station_active) {
    throw new ApiError(403, 'NFC-Station ist nicht aktiv.');
  }
  if (tag.tag_reward_id && !tag.reward_id) {
    throw new ApiError(403, 'NFC-Belohnung passt nicht zum Produkt.');
  }
  if (tag.reward_id && !tag.reward_active) {
    throw new ApiError(403, 'NFC-Belohnung ist nicht aktiv.');
  }

  assertPayloadMatchesAssignment(parsed, tag);

  const token = validateTagToken(parsed, tag);

  return {
    reason:
      tag.token_mode === 'rotating'
        ? 'Rotating NFC code accepted.'
        : 'Signed NFC token accepted.',
    tokenKey: token.key,
    tag: tagFromRow(tag),
    merchant: {
      id: tag.merchant_id,
      slug: tag.merchant_slug,
      name: tag.merchant_name,
      stampNfcEnabled: tag.merchant_stamp_nfc_enabled,
      stampReceiptsEnabled: tag.merchant_stamp_receipts_enabled,
    },
    station: tag.station_id
      ? {
          id: tag.station_id,
          address: tag.station_address,
          city: tag.station_city,
          latitude: tag.station_latitude,
          longitude: tag.station_longitude,
        }
      : null,
    product: {
      id: tag.product_id,
      slug: tag.product_slug,
      name: tag.product_name,
      stampNfcEnabled: tag.product_stamp_nfc_enabled,
      stampReceiptsEnabled: tag.product_stamp_receipts_enabled,
    },
    reward: tag.reward_id
      ? {
          id: tag.reward_id,
          title: tag.reward_title,
          requiredStamps: tag.reward_required_stamps,
        }
      : null,
  };
}

export function createSignedToken({
  tagUid,
  merchantId,
  stationId = '',
  productId,
  rewardId = '',
  nonce,
  secret,
}) {
  return createHmac('sha256', secret)
    .update(
      signedTokenMessage({
        tagUid,
        merchantId,
        stationId,
        productId,
        rewardId,
        nonce,
      }),
    )
    .digest('hex');
}

export function hashRotatingCode(tagUid, code) {
  return createHash('sha256').update(`${tagUid}.${code}`).digest('hex');
}

async function findTag(client, tagUid) {
  const tagResult = await client.query(
    `
      SELECT
        nt.id,
        nt.tag_uid,
        nt.status,
        nt.token_mode,
        nt.signature_secret,
        nt.signature_required,
        nt.reward_id AS tag_reward_id,
        nt.rotating_code_hash,
        nt.rotating_code_expires_at,
        nt.active,
        nt.expires_at,
        nt.reassigned_to_tag_id,
        nt.reassigned_at,
        m.id AS merchant_id,
        m.slug AS merchant_slug,
        m.name AS merchant_name,
        m.active AS merchant_active,
        m.stamp_nfc_enabled AS merchant_stamp_nfc_enabled,
        m.stamp_receipts_enabled AS merchant_stamp_receipts_enabled,
        ml.id AS station_id,
        ml.address AS station_address,
        ml.city AS station_city,
        ml.latitude AS station_latitude,
        ml.longitude AS station_longitude,
        ml.active AS station_active,
        p.id AS product_id,
        p.slug AS product_slug,
        p.name AS product_name,
        p.stamp_nfc_enabled AS product_stamp_nfc_enabled,
        p.stamp_receipts_enabled AS product_stamp_receipts_enabled,
        p.active AS product_active,
        pr.id AS reward_id,
        pr.title AS reward_title,
        pr.required_stamps AS reward_required_stamps,
        pr.active AS reward_active
      FROM nfc_tags nt
      JOIN merchants m ON m.id = nt.merchant_id
      LEFT JOIN merchant_locations ml ON ml.id = nt.station_id
      JOIN products p ON p.id = nt.product_id
      LEFT JOIN product_rewards pr ON pr.id = nt.reward_id AND pr.product_id = nt.product_id
      WHERE nt.tag_uid = $1
      FOR UPDATE OF nt
    `,
    [tagUid],
  );
  if (tagResult.rowCount === 0) {
    throw new ApiError(404, 'NFC-Tag ist nicht registriert.');
  }
  return tagResult.rows[0];
}

async function effectiveTagStatus(client, tag) {
  if (!tag.active && tag.status === 'active') {
    return 'disabled';
  }

  if (
    tag.status === 'active' &&
    tag.expires_at &&
    new Date(tag.expires_at) < new Date()
  ) {
    await client.query(
      `
        UPDATE nfc_tags
        SET status = 'expired', active = false, updated_at = now()
        WHERE id = $1
      `,
      [tag.id],
    );
    return 'expired';
  }

  return tag.status;
}

function assertPayloadMatchesAssignment(parsed, tag) {
  assertMatches(parsed.merchantHint, [
    tag.merchant_id,
    tag.merchant_slug,
    normalizeName(tag.merchant_name),
  ], 'NFC-Tag passt nicht zum Haendler.');

  assertMatches(parsed.stationHint, [tag.station_id], 'NFC-Tag passt nicht zur Station.');

  assertMatches(parsed.productHint, [
    tag.product_id,
    tag.product_slug,
    normalizeName(tag.product_name),
  ], 'NFC-Tag passt nicht zum Produkt.');

  assertMatches(parsed.rewardHint, [tag.reward_id], 'NFC-Tag passt nicht zur Belohnung.');
}

function assertMatches(value, allowedValues, message) {
  if (!value) {
    return;
  }
  const normalizedValue = normalizeComparable(value);
  const allowed = allowedValues
    .filter((item) => item !== null && item !== undefined)
    .map((item) => normalizeComparable(item));
  if (!allowed.includes(normalizedValue)) {
    throw new ApiError(403, message);
  }
}

function validateTagToken(parsed, tag) {
  if (tag.token_mode === 'rotating') {
    return validateRotatingCode(parsed, tag);
  }
  return validateSignature(parsed, tag);
}

function validateSignature(parsed, tag) {
  if (!parsed.nonce || !parsed.signature || !tag.signature_secret) {
    throw new ApiError(400, 'Signierter NFC-Inhalt erforderlich.');
  }

  const expected = createSignedToken({
    tagUid: tag.tag_uid,
    merchantId: tag.merchant_id,
    stationId: tag.station_id ?? '',
    productId: tag.product_id,
    rewardId: tag.reward_id ?? '',
    nonce: parsed.nonce,
    secret: tag.signature_secret,
  });

  // Backward-compatible with the first prototype format.
  const legacyExpected = createHmac('sha256', tag.signature_secret)
    .update(`${tag.tag_uid}.${parsed.nonce}`)
    .digest('hex');

  if (!safeEqualHex(expected, parsed.signature) && !safeEqualHex(legacyExpected, parsed.signature)) {
    throw new ApiError(403, 'Ungueltige NFC-Signatur.');
  }

  return { key: parsed.nonce };
}

function validateRotatingCode(parsed, tag) {
  if (!parsed.rotatingCode || !tag.rotating_code_hash) {
    throw new ApiError(400, 'Rotierender NFC-Code erforderlich.');
  }

  if (
    tag.rotating_code_expires_at &&
    new Date(tag.rotating_code_expires_at) < new Date()
  ) {
    throw new ApiError(403, 'Rotierender NFC-Code ist abgelaufen.');
  }

  const actualHash = hashRotatingCode(tag.tag_uid, parsed.rotatingCode);
  if (!safeEqualHex(tag.rotating_code_hash, actualHash)) {
    throw new ApiError(403, 'Ungueltiger NFC-Code.');
  }

  return { key: parsed.rotatingCode };
}

function tagFromRow(tag) {
  return {
    id: tag.id,
    tagUid: tag.tag_uid,
    status: tag.status,
    tokenMode: tag.token_mode,
    expiresAt: tag.expires_at,
    reassignedToTagId: tag.reassigned_to_tag_id,
  };
}

function signedTokenMessage({
  tagUid,
  merchantId,
  stationId,
  productId,
  rewardId,
  nonce,
}) {
  return [
    `tag:${tagUid}`,
    `merchant:${merchantId}`,
    `station:${stationId ?? ''}`,
    `product:${productId}`,
    `reward:${rewardId ?? ''}`,
    `nonce:${nonce}`,
  ].join('|');
}

function normalizeComparable(value) {
  return normalizeName(String(value));
}

function safeEqualHex(expected, actual) {
  if (!actual || !/^[a-f0-9]+$/i.test(actual)) {
    return false;
  }
  const a = Buffer.from(expected, 'hex');
  const b = Buffer.from(actual, 'hex');
  if (a.length !== b.length) {
    return false;
  }
  return timingSafeEqual(a, b);
}
