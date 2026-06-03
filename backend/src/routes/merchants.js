import { Router } from 'express';

import { pool } from '../db/pool.js';
import { ApiError } from '../middleware/error.js';
import { requireAuth } from '../middleware/auth.js';

export const merchantsRouter = Router();

merchantsRouter.use(requireAuth);

function merchantFromRow(row) {
  return {
    id: row.id,
    slug: row.slug,
    name: row.name,
    active: row.active,
    logoUrl: row.logo_url,
    stampNfcEnabled: row.stamp_nfc_enabled,
    stampReceiptsEnabled: row.stamp_receipts_enabled,
    openingHours: row.opening_hours ?? [],
    location: row.location_id
      ? {
          id: row.location_id,
          address: row.address,
          city: row.city,
          latitude: Number(row.latitude),
          longitude: Number(row.longitude),
        }
      : null,
    products: [],
  };
}

function productFromRow(row) {
  return {
    id: row.product_id,
    slug: row.product_slug,
    name: row.product_name,
    stampGoal: row.stamp_goal,
    stampNfcEnabled: row.product_stamp_nfc_enabled,
    stampReceiptsEnabled: row.product_stamp_receipts_enabled,
    active: row.product_active,
    rewards: row.reward_id
      ? [
          {
            id: row.reward_id,
            title: row.reward_title,
            description: row.reward_description,
            requiredStamps: row.required_stamps,
            active: row.reward_active,
          },
        ]
      : [],
  };
}

async function getProductsByMerchant(merchantIds) {
  if (merchantIds.length === 0) {
    return new Map();
  }

  const result = await pool.query(
    `
      SELECT
        p.merchant_id,
        p.id AS product_id,
        p.slug AS product_slug,
        p.name AS product_name,
        p.stamp_goal,
        p.stamp_nfc_enabled AS product_stamp_nfc_enabled,
        p.stamp_receipts_enabled AS product_stamp_receipts_enabled,
        p.active AS product_active,
        pr.id AS reward_id,
        pr.title AS reward_title,
        pr.description AS reward_description,
        pr.required_stamps,
        pr.active AS reward_active
      FROM products p
      LEFT JOIN product_rewards pr
        ON pr.product_id = p.id AND pr.active = true
      WHERE p.merchant_id = ANY($1::uuid[])
        AND p.active = true
      ORDER BY p.name, pr.required_stamps
    `,
    [merchantIds],
  );

  const productsByMerchant = new Map();
  const productsById = new Map();
  for (const row of result.rows) {
    let product = productsById.get(row.product_id);
    if (!product) {
      product = productFromRow(row);
      productsById.set(row.product_id, product);
      const merchantProducts = productsByMerchant.get(row.merchant_id) ?? [];
      merchantProducts.push(product);
      productsByMerchant.set(row.merchant_id, merchantProducts);
      continue;
    }

    if (row.reward_id) {
      product.rewards.push({
        id: row.reward_id,
        title: row.reward_title,
        description: row.reward_description,
        requiredStamps: row.required_stamps,
        active: row.reward_active,
      });
    }
  }

  return productsByMerchant;
}

merchantsRouter.get('/', async (req, res, next) => {
  try {
    const result = await pool.query(`
      SELECT
        m.id, m.slug, m.name, m.active, m.logo_url,
        m.stamp_nfc_enabled, m.stamp_receipts_enabled, m.opening_hours,
        ml.id AS location_id, ml.address, ml.city, ml.latitude, ml.longitude
      FROM merchants m
      LEFT JOIN LATERAL (
        SELECT *
        FROM merchant_locations
        WHERE merchant_id = m.id AND active = true
        ORDER BY created_at
        LIMIT 1
      ) ml ON true
      WHERE m.active = true
      ORDER BY m.name
    `);
    const merchants = result.rows.map(merchantFromRow);
    const productsByMerchant = await getProductsByMerchant(
      merchants.map((merchant) => merchant.id),
    );
    for (const merchant of merchants) {
      merchant.products = productsByMerchant.get(merchant.id) ?? [];
    }
    res.json({ merchants });
  } catch (error) {
    next(error);
  }
});

merchantsRouter.get('/:idOrSlug/products', async (req, res, next) => {
  try {
    const merchantResult = await pool.query(
      'SELECT id, slug, name, logo_url, stamp_nfc_enabled, stamp_receipts_enabled, opening_hours FROM merchants WHERE id::text = $1 OR slug = $1',
      [req.params.idOrSlug],
    );
    if (merchantResult.rowCount === 0) {
      throw new ApiError(404, 'Haendler nicht gefunden.');
    }

    const productsResult = await pool.query(
      `
        SELECT
          p.id AS product_id,
          p.slug AS product_slug,
          p.name AS product_name,
          p.stamp_goal,
          p.stamp_nfc_enabled AS product_stamp_nfc_enabled,
          p.stamp_receipts_enabled AS product_stamp_receipts_enabled,
          p.active AS product_active,
          pr.id AS reward_id,
          pr.title AS reward_title,
          pr.description AS reward_description,
          pr.required_stamps,
          pr.active AS reward_active
        FROM products p
        LEFT JOIN product_rewards pr
          ON pr.product_id = p.id AND pr.active = true
        WHERE p.merchant_id = $1 AND p.active = true
        ORDER BY p.name, pr.required_stamps
      `,
      [merchantResult.rows[0].id],
    );
    const products = [];
    const productsById = new Map();
    for (const row of productsResult.rows) {
      let product = productsById.get(row.product_id);
      if (!product) {
        product = productFromRow(row);
        productsById.set(row.product_id, product);
        products.push(product);
        continue;
      }
      if (row.reward_id) {
        product.rewards.push({
          id: row.reward_id,
          title: row.reward_title,
          description: row.reward_description,
          requiredStamps: row.required_stamps,
          active: row.reward_active,
        });
      }
    }

    const merchant = merchantResult.rows[0];
    res.json({
      merchant: {
        id: merchant.id,
        slug: merchant.slug,
        name: merchant.name,
        logoUrl: merchant.logo_url,
        stampNfcEnabled: merchant.stamp_nfc_enabled,
        stampReceiptsEnabled: merchant.stamp_receipts_enabled,
        openingHours: merchant.opening_hours ?? [],
      },
      products,
    });
  } catch (error) {
    next(error);
  }
});
