export function profileFromRow(row) {
  return {
    userId: row.user_id,
    displayName: row.display_name,
    avatarUrl: row.avatar_url,
    locale: row.locale,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

export async function ensureUserProfile(client, user, options = {}) {
  const displayName =
    options.displayName?.trim() ||
    user.display_name?.trim() ||
    user.email?.split('@')[0] ||
    'SAM User';
  const avatarUrl = options.avatarUrl?.trim() || null;

  const result = await client.query(
    `
      INSERT INTO user_profiles (user_id, display_name, avatar_url)
      VALUES ($1, $2, $3)
      ON CONFLICT (user_id)
      DO UPDATE SET
        display_name = COALESCE(NULLIF(user_profiles.display_name, ''), EXCLUDED.display_name),
        avatar_url = COALESCE(user_profiles.avatar_url, EXCLUDED.avatar_url),
        updated_at = now()
      RETURNING user_id, display_name, avatar_url, locale, created_at, updated_at
    `,
    [user.id, displayName, avatarUrl],
  );

  return profileFromRow(result.rows[0]);
}
