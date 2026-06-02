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
    location: row.location_id
      ? {
          id: row.location_id,
          address: row.address,
          city: row.city,
          latitude: Number(row.latitude),
          longitude: Number(row.longitude),
        }
      : null,
  };
}

merchantsRouter.get('/', async (req, res, next) => {
  try {
    const result = await pool.query(`
      SELECT
        m.id, m.slug, m.name, m.active,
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
    res.json({ merchants: result.rows.map(merchantFromRow) });
  } catch (error) {
    next(error);
  }
});

merchantsRouter.get('/:idOrSlug/products', async (req, res, next) => {
  try {
    const merchantResult = await pool.query(
      'SELECT id, slug, name FROM merchants WHERE id::text = $1 OR slug = $1',
      [req.params.idOrSlug],
    );
    if (merchantResult.rowCount === 0) {
      throw new ApiError(404, 'Haendler nicht gefunden.');
    }

    const productsResult = await pool.query(
      `
        SELECT id, slug, name, stamp_goal, active
        FROM products
        WHERE merchant_id = $1 AND active = true
        ORDER BY name
      `,
      [merchantResult.rows[0].id],
    );

    res.json({
      merchant: merchantResult.rows[0],
      products: productsResult.rows.map((row) => ({
        id: row.id,
        slug: row.slug,
        name: row.name,
        stampGoal: row.stamp_goal,
        active: row.active,
      })),
    });
  } catch (error) {
    next(error);
  }
});
