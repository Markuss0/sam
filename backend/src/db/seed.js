import bcrypt from 'bcryptjs';

import { pool } from './pool.js';
import { ensureUserProfile } from '../services/userProfiles.js';

const merchants = [
  {
    slug: 'kaffeeplatz',
    name: 'Kaffeeplatz',
    address: 'Neubaugasse 24',
    city: 'Wien',
    latitude: 48.2006,
    longitude: 16.3501,
    products: [
      { slug: 'cappuccino', name: 'Cappuccino', stampGoal: 10 },
      { slug: 'espresso', name: 'Espresso', stampGoal: 10 },
    ],
  },
  {
    slug: 'marktbar',
    name: 'Marktbar',
    address: 'Kettenbrueckengasse 17',
    city: 'Wien',
    latitude: 48.1962,
    longitude: 16.3608,
    products: [{ slug: 'mittagsmenue', name: 'Mittagsmenue', stampGoal: 8 }],
  },
  {
    slug: 'baecker27',
    name: 'Baecker 27',
    address: 'Landstrasser Hauptstrasse 27',
    city: 'Wien',
    latitude: 48.2038,
    longitude: 16.3923,
    products: [{ slug: 'croissant', name: 'Croissant', stampGoal: 6 }],
  },
];

async function upsertMerchant(client, merchant) {
  const merchantResult = await client.query(
    `
      INSERT INTO merchants (slug, name)
      VALUES ($1, $2)
      ON CONFLICT (slug)
      DO UPDATE SET name = EXCLUDED.name, updated_at = now()
      RETURNING id
    `,
    [merchant.slug, merchant.name],
  );
  const merchantId = merchantResult.rows[0].id;

  await client.query(
    `
      INSERT INTO merchant_locations (merchant_id, address, city, latitude, longitude)
      VALUES ($1, $2, $3, $4, $5)
      ON CONFLICT DO NOTHING
    `,
    [
      merchantId,
      merchant.address,
      merchant.city,
      merchant.latitude,
      merchant.longitude,
    ],
  );

  for (const product of merchant.products) {
    const productResult = await client.query(
      `
        INSERT INTO products (merchant_id, slug, name, stamp_goal)
        VALUES ($1, $2, $3, $4)
        ON CONFLICT (merchant_id, slug)
        DO UPDATE SET name = EXCLUDED.name, stamp_goal = EXCLUDED.stamp_goal, updated_at = now()
        RETURNING id
      `,
      [merchantId, product.slug, product.name, product.stampGoal],
    );

    await client.query(
      `
        INSERT INTO nfc_tags (tag_uid, merchant_id, product_id, signature_required, active)
        VALUES ($1, $2, $3, false, true)
        ON CONFLICT (tag_uid)
        DO UPDATE SET merchant_id = EXCLUDED.merchant_id, product_id = EXCLUDED.product_id, updated_at = now()
      `,
      [`demo-${merchant.slug}-${product.slug}`, merchantId, productResult.rows[0].id],
    );
  }
}

async function main() {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    for (const merchant of merchants) {
      await upsertMerchant(client, merchant);
    }

    const passwordHash = await bcrypt.hash('sam-demo-password', 12);
    const userResult = await client.query(
      `
        INSERT INTO users (email, password_hash, display_name)
        VALUES ($1, $2, $3)
        ON CONFLICT (email)
        DO UPDATE SET display_name = EXCLUDED.display_name, updated_at = now()
        RETURNING id, email, display_name, created_at
      `,
      ['demo@sam.local', passwordHash, 'Sam'],
    );
    await ensureUserProfile(client, userResult.rows[0]);

    await client.query('COMMIT');
    console.log('Database seed complete.');
    console.log('Demo login: demo@sam.local / sam-demo-password');
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
  }
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
