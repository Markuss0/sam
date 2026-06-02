import { ApiError } from '../middleware/error.js';

export async function validateNfcUserEligibility({
  client,
  userId,
  productId,
}) {
  const userResult = await client.query(
    `
      SELECT u.id, u.status, up.user_id AS profile_user_id
      FROM users u
      LEFT JOIN user_profiles up ON up.user_id = u.id
      WHERE u.id = $1
      FOR UPDATE OF u
    `,
    [userId],
  );

  if (userResult.rowCount === 0) {
    throw new ApiError(401, 'Ungueltiger Benutzer-Token.');
  }

  const user = userResult.rows[0];
  if (user.status !== 'active') {
    throw new ApiError(403, 'Benutzerkonto ist deaktiviert.');
  }

  if (!user.profile_user_id) {
    throw new ApiError(403, 'Benutzerprofil fehlt.');
  }

  const completeCardResult = await client.query(
    `
      SELECT id
      FROM stamp_cards
      WHERE user_id = $1 AND product_id = $2 AND status = 'complete'
      LIMIT 1
      FOR UPDATE
    `,
    [userId, productId],
  );

  if (completeCardResult.rowCount > 0) {
    throw new ApiError(
      409,
      'Diese Stempelkarte ist bereits voll. Bitte loese sie zuerst ein.',
    );
  }
}
