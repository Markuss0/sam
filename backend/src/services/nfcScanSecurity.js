import { ApiError } from '../middleware/error.js';
import { parseNfcPayload } from './nfcTags.js';

const rateLimits = {
  userPerMinute: 12,
  userPerTenMinutes: 40,
  rejectedPerTenMinutes: 10,
  ipPerMinute: 30,
};

export function nfcScanContext(req, payload) {
  const parsed = parseNfcPayload(payload);
  const forwardedFor = req.get('x-forwarded-for')?.split(',')[0]?.trim();
  return {
    userId: req.user.id,
    payload,
    parsed,
    tagUid: parsed.tagUid ?? null,
    scanToken: parsed.nonce ?? parsed.rotatingCode ?? null,
    ipAddress: forwardedFor || req.ip || req.socket?.remoteAddress || null,
    userAgent: req.get('user-agent') ?? null,
  };
}

export async function resolveNfcTagId(client, tagUid) {
  if (!tagUid) {
    return null;
  }

  const result = await client.query(
    'SELECT id FROM nfc_tags WHERE tag_uid = $1',
    [tagUid],
  );
  return result.rows[0]?.id ?? null;
}

export async function checkNfcRateLimit(client, context) {
  const result = await client.query(
    `
      SELECT
        COUNT(*) FILTER (
          WHERE user_id = $1 AND created_at > now() - interval '1 minute'
        )::int AS user_minute,
        COUNT(*) FILTER (
          WHERE user_id = $1 AND created_at > now() - interval '10 minutes'
        )::int AS user_ten_minutes,
        COUNT(*) FILTER (
          WHERE user_id = $1 AND status = 'rejected' AND created_at > now() - interval '10 minutes'
        )::int AS rejected_ten_minutes,
        COUNT(*) FILTER (
          WHERE $2::text IS NOT NULL
            AND ip_address = $2
            AND created_at > now() - interval '1 minute'
        )::int AS ip_minute
      FROM nfc_scan_logs
      WHERE created_at > now() - interval '10 minutes'
        AND (user_id = $1 OR ($2::text IS NOT NULL AND ip_address = $2))
    `,
    [context.userId, context.ipAddress],
  );

  const counts = result.rows[0];
  const reasons = [];
  if (counts.user_minute >= rateLimits.userPerMinute) {
    reasons.push('user_rate_1m');
  }
  if (counts.user_ten_minutes >= rateLimits.userPerTenMinutes) {
    reasons.push('user_rate_10m');
  }
  if (counts.rejected_ten_minutes >= rateLimits.rejectedPerTenMinutes) {
    reasons.push('rejected_rate_10m');
  }
  if (counts.ip_minute >= rateLimits.ipPerMinute) {
    reasons.push('ip_rate_1m');
  }

  return {
    limited: reasons.length > 0,
    reasons,
    riskScore: reasons.length > 0 ? 100 : 0,
    message: 'Zu viele NFC-Scans. Bitte kurz warten.',
    counts,
  };
}

export async function assessSuspiciousNfcScan(
  client,
  context,
  { status, extraReasons = [] } = {},
) {
  const result = await client.query(
    `
      SELECT
        COUNT(*) FILTER (
          WHERE $2::uuid IS NOT NULL
            AND nfc_tag_id = $2::uuid
            AND created_at > now() - interval '10 minutes'
        )::int AS same_tag_ten_minutes,
        COUNT(*) FILTER (
          WHERE payload = $3
            AND created_at > now() - interval '10 minutes'
        )::int AS same_payload_ten_minutes,
        COUNT(*) FILTER (
          WHERE status = 'rejected'
            AND created_at > now() - interval '10 minutes'
        )::int AS rejected_ten_minutes,
        COUNT(*) FILTER (
          WHERE suspicious = true
            AND created_at > now() - interval '1 hour'
        )::int AS suspicious_hour
      FROM nfc_scan_logs
      WHERE user_id = $1
        AND created_at > now() - interval '1 hour'
    `,
    [context.userId, context.tagId, context.payload],
  );

  const counts = result.rows[0];
  const reasons = [...extraReasons];
  let score = 0;

  if (counts.same_tag_ten_minutes >= 6) {
    reasons.push('repeated_same_tag');
    score += 35;
  }
  if (counts.same_payload_ten_minutes >= 1) {
    reasons.push('repeated_same_payload');
    score += 35;
  }
  if (counts.rejected_ten_minutes >= 3) {
    reasons.push('many_recent_rejections');
    score += 30;
  }
  if (counts.suspicious_hour >= 2) {
    reasons.push('recent_suspicious_activity');
    score += 20;
  }
  if (status === 'rejected') {
    score += 10;
  }

  score = Math.min(score, 100);
  return {
    suspicious: score >= 50,
    riskScore: score,
    riskReasons: [...new Set(reasons)],
    counts,
  };
}

export async function logNfcScan(
  client,
  {
    context,
    status,
    reason,
    suspicious = false,
    riskScore = 0,
    riskReasons = [],
  },
) {
  const result = await client.query(
    `
      INSERT INTO nfc_scan_logs (
        user_id,
        nfc_tag_id,
        tag_uid,
        payload,
        nonce,
        status,
        reason,
        ip_address,
        user_agent,
        suspicious,
        risk_score,
        risk_reasons
      )
      VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
      RETURNING
        id,
        status,
        reason,
        nonce,
        suspicious,
        risk_score,
        risk_reasons,
        created_at
    `,
    [
      context.userId,
      context.tagId ?? null,
      context.tagUid ?? null,
      context.payload,
      context.scanToken ?? null,
      status,
      reason,
      context.ipAddress,
      context.userAgent,
      suspicious,
      riskScore,
      riskReasons,
    ],
  );
  return result.rows[0];
}

export async function markNfcScanRejected(
  client,
  {
    scanLogId,
    reason,
    suspicious = false,
    riskScore = 0,
    riskReasons = [],
  },
) {
  const result = await client.query(
    `
      UPDATE nfc_scan_logs
      SET
        status = 'rejected',
        reason = $2,
        suspicious = $3,
        risk_score = $4,
        risk_reasons = $5
      WHERE id = $1
      RETURNING
        id,
        status,
        reason,
        nonce,
        suspicious,
        risk_score,
        risk_reasons,
        created_at
    `,
    [scanLogId, reason, suspicious, riskScore, riskReasons],
  );
  return result.rows[0];
}

export function apiErrorForScan(error) {
  if (error instanceof ApiError) {
    return error;
  }
  return new ApiError(500, 'NFC-Scan konnte nicht verarbeitet werden.');
}
