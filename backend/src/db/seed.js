import bcrypt from 'bcryptjs';

import { pool } from './pool.js';
import { hashRotatingCode } from '../services/nfcTags.js';
import { ensureUserProfile } from '../services/userProfiles.js';

const merchants = [
  {
    slug: 'kaffeeplatz',
    name: 'Kaffeeplatz',
    logoUrl: imageUrl('1495474472287-4d71bcdd2085'),
    address: 'Neubaugasse 24',
    city: 'Wien',
    latitude: 48.2006,
    longitude: 16.3501,
    openingHours: weekdayHours('07:30', '18:30', {
      6: ['08:30', '17:00'],
      7: null,
    }),
    products: [
      {
        slug: 'cappuccino',
        name: 'Cappuccino',
        stampGoal: 10,
        stampNfcEnabled: true,
        stampReceiptsEnabled: true,
        reward: {
          title: 'Gratis Cappuccino',
          description: 'Nach 10 Stempeln geht der naechste Cappuccino aufs Haus.',
        },
      },
      {
        slug: 'espresso',
        name: 'Espresso',
        stampGoal: 10,
        stampNfcEnabled: true,
        stampReceiptsEnabled: false,
        reward: {
          title: 'Gratis Espresso',
          description: 'Der 11. Espresso ist kostenlos.',
        },
      },
    ],
  },
  {
    slug: 'marktbar',
    name: 'Marktbar',
    logoUrl: imageUrl('1514933651103-005eec06c04b'),
    address: 'Kettenbrueckengasse 17',
    city: 'Wien',
    latitude: 48.1962,
    longitude: 16.3608,
    openingHours: weekdayHours('11:00', '22:00', {
      6: ['10:00', '22:00'],
      7: ['10:00', '18:00'],
    }),
    products: [
      {
        slug: 'mittagsmenue',
        name: 'Mittagsmenue',
        stampGoal: 8,
        stampNfcEnabled: false,
        stampReceiptsEnabled: true,
        reward: {
          title: 'Gratis Mittagsmenue',
          description: 'Ein Mittagsmenue gratis nach 8 Besuchen.',
        },
      },
    ],
  },
  {
    slug: 'baecker27',
    name: 'Baecker 27',
    logoUrl: imageUrl('1509440159596-0249088772ff'),
    address: 'Landstrasser Hauptstrasse 27',
    city: 'Wien',
    latitude: 48.2038,
    longitude: 16.3923,
    openingHours: weekdayHours('06:30', '18:00', {
      6: ['07:00', '13:00'],
      7: null,
    }),
    products: [
      {
        slug: 'croissant',
        name: 'Croissant',
        stampGoal: 6,
        reward: {
          title: 'Gratis Croissant',
          description: 'Nach 6 Stempeln gibt es ein Croissant gratis.',
        },
      },
    ],
  },
  {
    slug: 'mur-kaffee',
    name: 'Mur Kaffee',
    logoUrl: imageUrl('1501339847302-ac426a4a7cbb'),
    address: 'Lendplatz 12',
    city: 'Graz',
    latitude: 47.0731,
    longitude: 15.4317,
    openingHours: weekdayHours('07:30', '19:00', {
      6: ['08:00', '18:00'],
      7: ['09:00', '16:00'],
    }),
    products: [
      {
        slug: 'flat-white',
        name: 'Flat White',
        stampGoal: 9,
        reward: {
          title: 'Flat White gratis',
          description: 'Der 10. Flat White ist kostenlos.',
        },
      },
      {
        slug: 'eiskaffee',
        name: 'Eiskaffee',
        stampGoal: 7,
        reward: {
          title: 'Sommer-Bonus',
          description: 'Nach 7 Eiskaffees gibt es einen Eiskaffee gratis.',
        },
      },
    ],
  },
  {
    slug: 'schlossberg-bistro',
    name: 'Schlossberg Bistro',
    logoUrl: imageUrl('1546069901-ba9599a7e63c'),
    address: 'Sackstrasse 18',
    city: 'Graz',
    latitude: 47.0714,
    longitude: 15.4386,
    openingHours: weekdayHours('10:30', '21:00', {
      6: ['10:30', '22:00'],
      7: ['10:30', '17:00'],
    }),
    products: [
      {
        slug: 'lunch-bowl',
        name: 'Lunch Bowl',
        stampGoal: 8,
        reward: {
          title: 'Gratis Lunch Bowl',
          description: 'Eine Lunch Bowl gratis nach 8 Stempeln.',
        },
      },
    ],
  },
  {
    slug: 'billa-theodor-koerner',
    name: 'BILLA Theodor-Koerner-Strasse',
    logoUrl:
      'https://upload.wikimedia.org/wikipedia/commons/thumb/d/db/Billa-Logo.svg/320px-Billa-Logo.svg.png',
    address: 'Theodor-Koerner-Strasse 122',
    city: 'Graz',
    latitude: 47.0919,
    longitude: 15.4253,
    stampNfcEnabled: false,
    stampReceiptsEnabled: true,
    openingHours: weekdayHours('07:15', '19:30', {
      6: ['07:15', '18:00'],
      7: null,
    }),
    products: [
      {
        slug: 'pepsi-zero',
        name: 'Pepsi Zero',
        stampGoal: 6,
        stampNfcEnabled: false,
        stampReceiptsEnabled: true,
        reward: {
          title: 'Gratis Pepsi Zero',
          description:
            'Nach 6 per Rechnung erkannten Pepsi Zero gibt es eine Pepsi Zero gratis.',
        },
      },
    ],
  },
  {
    slug: 'thermen-baeckerei',
    name: 'Thermen Baeckerei',
    logoUrl: imageUrl('1517433670267-08bbd4be890f'),
    address: 'Hauptplatz 7',
    city: 'Fuerstenfeld',
    latitude: 47.0514,
    longitude: 16.0790,
    openingHours: weekdayHours('06:00', '18:00', {
      6: ['06:30', '12:30'],
      7: null,
    }),
    products: [
      {
        slug: 'kaffee-und-kipferl',
        name: 'Kaffee und Kipferl',
        stampGoal: 6,
        reward: {
          title: 'Fruehstueck gratis',
          description: 'Nach 6 Stempeln gibt es Kaffee und Kipferl gratis.',
        },
      },
    ],
  },
  {
    slug: 'loipersdorf-snack',
    name: 'Loipersdorf Snack',
    logoUrl: imageUrl('1505252585461-04db1eb84625'),
    address: 'Thermenstrasse 14',
    city: 'Fuerstenfeld',
    latitude: 47.0107,
    longitude: 16.1075,
    openingHours: weekdayHours('09:00', '20:00', {
      6: ['09:00', '20:00'],
      7: ['09:00', '20:00'],
    }),
    products: [
      {
        slug: 'smoothie',
        name: 'Smoothie',
        stampGoal: 5,
        reward: {
          title: 'Gratis Smoothie',
          description: 'Der 6. Smoothie ist gratis.',
        },
      },
      {
        slug: 'salatbox',
        name: 'Salatbox',
        stampGoal: 8,
        reward: {
          title: 'Salatbox Bonus',
          description: 'Nach 8 Salatboxen bekommst du eine Salatbox gratis.',
        },
      },
    ],
  },
];

function imageUrl(photoId) {
  return `https://images.unsplash.com/photo-${photoId}?auto=format&fit=crop&w=256&h=256&q=80`;
}

function weekdayHours(defaultOpen, defaultClose, overrides = {}) {
  return Array.from({ length: 7 }, (_, index) => {
    const dayOfWeek = index + 1;
    const override = Object.prototype.hasOwnProperty.call(overrides, dayOfWeek)
      ? overrides[dayOfWeek]
      : [defaultOpen, defaultClose];
    return {
      dayOfWeek,
      closed: override === null,
      opensAt: override === null ? null : override[0],
      closesAt: override === null ? null : override[1],
    };
  });
}

async function upsertMerchant(client, merchant) {
  const merchantResult = await client.query(
    `
      INSERT INTO merchants (
        slug,
        name,
        active,
        logo_url,
        stamp_nfc_enabled,
        stamp_receipts_enabled,
        opening_hours
      )
      VALUES ($1, $2, true, $3, $4, $5, $6::jsonb)
      ON CONFLICT (slug)
      DO UPDATE SET
        name = EXCLUDED.name,
        active = true,
        logo_url = EXCLUDED.logo_url,
        stamp_nfc_enabled = EXCLUDED.stamp_nfc_enabled,
        stamp_receipts_enabled = EXCLUDED.stamp_receipts_enabled,
        opening_hours = EXCLUDED.opening_hours,
        updated_at = now()
      RETURNING id
    `,
    [
      merchant.slug,
      merchant.name,
      merchant.logoUrl ?? null,
      merchant.stampNfcEnabled ?? true,
      merchant.stampReceiptsEnabled ?? true,
      JSON.stringify(merchant.openingHours),
    ],
  );
  const merchantId = merchantResult.rows[0].id;

  await client.query(
    'UPDATE merchant_locations SET active = false WHERE merchant_id = $1',
    [merchantId],
  );

  const locationResult = await client.query(
    `
      INSERT INTO merchant_locations (merchant_id, address, city, latitude, longitude)
      VALUES ($1, $2, $3, $4, $5)
      RETURNING id
    `,
    [
      merchantId,
      merchant.address,
      merchant.city,
      merchant.latitude,
      merchant.longitude,
    ],
  );
  const stationId = locationResult.rows[0].id;

  for (const product of merchant.products) {
    const productResult = await client.query(
      `
        INSERT INTO products (
          merchant_id,
          slug,
          name,
          stamp_goal,
          stamp_nfc_enabled,
          stamp_receipts_enabled,
          active
        )
        VALUES ($1, $2, $3, $4, $5, $6, true)
        ON CONFLICT (merchant_id, slug)
        DO UPDATE SET
          name = EXCLUDED.name,
          stamp_goal = EXCLUDED.stamp_goal,
          stamp_nfc_enabled = EXCLUDED.stamp_nfc_enabled,
          stamp_receipts_enabled = EXCLUDED.stamp_receipts_enabled,
          active = true,
          updated_at = now()
        RETURNING id, stamp_goal
      `,
      [
        merchantId,
        product.slug,
        product.name,
        product.stampGoal,
        product.stampNfcEnabled ?? true,
        product.stampReceiptsEnabled ?? true,
      ],
    );
    const productId = productResult.rows[0].id;
    let rewardId = null;

    if (product.reward) {
      const rewardResult = await client.query(
        `
          INSERT INTO product_rewards (
            product_id, title, description, required_stamps, active
          )
          VALUES ($1, $2, $3, $4, true)
          ON CONFLICT (product_id, required_stamps)
          DO UPDATE SET
            title = EXCLUDED.title,
            description = EXCLUDED.description,
            active = true,
            updated_at = now()
          RETURNING id
        `,
        [
          productId,
          product.reward.title,
          product.reward.description,
          product.stampGoal,
        ],
      );
      rewardId = rewardResult.rows[0].id;
    }

    const tagUid = `demo-${merchant.slug}-${product.slug}`;
    const rotatingCode = `demo-code-${merchant.slug}-${product.slug}`;
    await client.query(
      `
        INSERT INTO nfc_tags (
          tag_uid,
          merchant_id,
          station_id,
          product_id,
          reward_id,
          status,
          token_mode,
          signature_required,
          rotating_code_hash,
          rotating_code_expires_at,
          active
        )
        VALUES ($1, $2, $3, $4, $5, 'active', 'rotating', false, $6, now() + interval '10 years', true)
        ON CONFLICT (tag_uid)
        DO UPDATE SET
          merchant_id = EXCLUDED.merchant_id,
          station_id = EXCLUDED.station_id,
          product_id = EXCLUDED.product_id,
          reward_id = EXCLUDED.reward_id,
          status = 'active',
          token_mode = 'rotating',
          signature_required = false,
          rotating_code_hash = EXCLUDED.rotating_code_hash,
          rotating_code_expires_at = EXCLUDED.rotating_code_expires_at,
          active = true,
          updated_at = now()
      `,
      [
        tagUid,
        merchantId,
        stationId,
        productId,
        rewardId,
        hashRotatingCode(tagUid, rotatingCode),
      ],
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
