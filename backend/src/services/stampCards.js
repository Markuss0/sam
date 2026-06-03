import { ApiError } from '../middleware/error.js';

export async function getStampCards(client, userId) {
  const result = await client.query(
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
      WHERE sc.user_id = $1
      ORDER BY sc.updated_at DESC
    `,
    [userId],
  );

  return result.rows.map(stampCardFromRow);
}

export function stampCardFromRow(row) {
  return {
    id: row.id,
    stampCount: row.stamp_count,
    stampGoal: row.stamp_goal,
    status: row.status,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    merchant: {
      id: row.merchant_id,
      slug: row.merchant_slug,
      name: row.merchant_name,
    },
    product: {
      id: row.product_id,
      slug: row.product_slug,
      name: row.product_name,
      stampNfcEnabled: row.product_stamp_nfc_enabled,
      stampReceiptsEnabled: row.product_stamp_receipts_enabled,
    },
  };
}

export async function applyStamp({
  client,
  userId,
  merchantId,
  productId,
  sourceType,
  sourceId = null,
  amount = 1,
}) {
  if (amount <= 0) {
    throw new ApiError(400, 'Stempelanzahl muss groesser als 0 sein.');
  }

  const productResult = await client.query(
    `
      SELECT
        p.id, p.slug AS product_slug, p.stamp_goal, p.name AS product_name,
        p.stamp_nfc_enabled AS product_stamp_nfc_enabled,
        p.stamp_receipts_enabled AS product_stamp_receipts_enabled,
        m.id AS merchant_id, m.slug AS merchant_slug, m.name AS merchant_name,
        m.stamp_nfc_enabled AS merchant_stamp_nfc_enabled,
        m.stamp_receipts_enabled AS merchant_stamp_receipts_enabled
      FROM products p
      JOIN merchants m ON m.id = p.merchant_id
      WHERE p.id = $1 AND p.merchant_id = $2 AND p.active = true AND m.active = true
    `,
    [productId, merchantId],
  );
  if (productResult.rowCount === 0) {
    throw new ApiError(404, 'Produkt ist bei diesem Haendler nicht aktiv.');
  }

  const product = productResult.rows[0];
  if (
    sourceType === 'nfc' &&
    (!product.merchant_stamp_nfc_enabled ||
      !product.product_stamp_nfc_enabled)
  ) {
    throw new ApiError(403, 'Diese Stempelkarte akzeptiert keine NFC-Stempel.');
  }
  if (
    sourceType === 'receipt' &&
    (!product.merchant_stamp_receipts_enabled ||
      !product.product_stamp_receipts_enabled)
  ) {
    throw new ApiError(
      403,
      'Diese Stempelkarte akzeptiert keine Rechnungs-Stempel.',
    );
  }

  const activeCardResult = await client.query(
    `
      SELECT id, stamp_count, stamp_goal, status
      FROM stamp_cards
      WHERE user_id = $1 AND product_id = $2 AND status = 'active'
      FOR UPDATE
    `,
    [userId, productId],
  );

  const card =
    activeCardResult.rows[0] ??
    (
      await client.query(
        `
          INSERT INTO stamp_cards (
            user_id, merchant_id, product_id, stamp_count, stamp_goal, status
          )
          VALUES ($1, $2, $3, 0, $4, 'active')
          RETURNING id, stamp_count, stamp_goal, status
        `,
        [userId, merchantId, productId, product.stamp_goal],
      )
    ).rows[0];

  const nextCount = Math.min(card.stamp_count + amount, card.stamp_goal);
  const nextStatus = nextCount >= card.stamp_goal ? 'complete' : 'active';

  const updatedResult = await client.query(
    `
      UPDATE stamp_cards
      SET stamp_count = $2, status = $3, updated_at = now()
      WHERE id = $1
      RETURNING
        id, stamp_count, stamp_goal, status, created_at, updated_at,
        $4::uuid AS merchant_id, $5::text AS merchant_slug, $6::text AS merchant_name,
        $7::uuid AS product_id, $8::text AS product_slug, $9::text AS product_name,
        $10::boolean AS product_stamp_nfc_enabled,
        $11::boolean AS product_stamp_receipts_enabled
    `,
    [
      card.id,
      nextCount,
      nextStatus,
      product.merchant_id,
      product.merchant_slug,
      product.merchant_name,
      product.id,
      product.product_slug,
      product.product_name,
      product.product_stamp_nfc_enabled,
      product.product_stamp_receipts_enabled,
    ],
  );

  const stampResult = await client.query(
    `
      INSERT INTO stamps (stamp_card_id, source_type, source_id, amount)
      VALUES ($1, $2, $3, $4)
      RETURNING id, created_at
    `,
    [card.id, sourceType, sourceId, amount],
  );

  const updatedCard = updatedResult.rows[0];

  return {
    stamp: stampResult.rows[0],
    card: stampCardFromRow(updatedCard),
  };
}
