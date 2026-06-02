import { Router } from 'express';
import { z } from 'zod';

import { withTransaction } from '../db/pool.js';
import { requireAuth } from '../middleware/auth.js';
import { ApiError } from '../middleware/error.js';
import { validateNfcUserEligibility } from '../services/nfcEligibility.js';
import {
  apiErrorForScan,
  assessSuspiciousNfcScan,
  checkNfcRateLimit,
  logNfcScan,
  markNfcScanRejected,
  nfcScanContext,
  resolveNfcTagId,
} from '../services/nfcScanSecurity.js';
import { validateNfcScan } from '../services/nfcTags.js';
import { applyStamp } from '../services/stampCards.js';

export const nfcRouter = Router();

const scanSchema = z.object({
  payload: z.string().min(1),
});

nfcRouter.use(requireAuth);

nfcRouter.post('/scan', async (req, res, next) => {
  try {
    const body = scanSchema.parse(req.body);
    const outcome = await withTransaction(async (client) => {
      const context = nfcScanContext(req, body.payload);
      context.tagId = await resolveNfcTagId(client, context.tagUid);

      const rateLimit = await checkNfcRateLimit(client, context);
      if (rateLimit.limited) {
        const scan = await logNfcScan(client, {
          context,
          status: 'rejected',
          reason: 'Rate limit exceeded.',
          suspicious: true,
          riskScore: rateLimit.riskScore,
          riskReasons: rateLimit.reasons,
        });
        return rejectedScan(
          new ApiError(429, rateLimit.message, {
            scan,
            riskReasons: rateLimit.reasons,
          }),
        );
      }

      let validation;
      try {
        validation = await validateNfcScan(client, body.payload);
        context.tagId = validation.tag?.id ?? context.tagId;
        context.tagUid = validation.tag?.tagUid ?? context.tagUid;
        context.scanToken = validation.tokenKey ?? context.scanToken;
      } catch (error) {
        const apiError = apiErrorForScan(error);
        const risk = await assessSuspiciousNfcScan(client, context, {
          status: 'rejected',
          extraReasons: ['validation_failed'],
        });
        const scan = await logNfcScan(client, {
          context,
          status: 'rejected',
          reason: apiError.message,
          suspicious: risk.suspicious,
          riskScore: risk.riskScore,
          riskReasons: risk.riskReasons,
        });
        apiError.details = { ...(apiError.details ?? {}), scan };
        return rejectedScan(apiError);
      }

      if (validation.tokenKey && validation.tag?.id) {
        const duplicate = await client.query(
          `
            SELECT id
            FROM nfc_scan_logs
            WHERE user_id = $1 AND nfc_tag_id = $2 AND nonce = $3 AND status = 'accepted'
          `,
          [req.user.id, validation.tag.id, validation.tokenKey],
        );
        if (duplicate.rowCount > 0) {
          const risk = await assessSuspiciousNfcScan(client, context, {
            status: 'rejected',
            extraReasons: ['duplicate_token'],
          });
          const scan = await logNfcScan(client, {
            context,
            status: 'rejected',
            reason: 'Duplicate NFC token.',
            suspicious: true,
            riskScore: Math.max(risk.riskScore, 85),
            riskReasons: risk.riskReasons,
          });
          return rejectedScan(
            new ApiError(409, 'NFC-Code wurde bereits verwendet.', { scan }),
          );
        }
      }

      try {
        await validateNfcUserEligibility({
          client,
          userId: req.user.id,
          productId: validation.product.id,
        });
      } catch (error) {
        const apiError = apiErrorForScan(error);
        const risk = await assessSuspiciousNfcScan(client, context, {
          status: 'rejected',
          extraReasons: ['eligibility_failed'],
        });
        const scan = await logNfcScan(client, {
          context,
          status: 'rejected',
          reason: apiError.message,
          suspicious: risk.suspicious,
          riskScore: risk.riskScore,
          riskReasons: risk.riskReasons,
        });
        apiError.details = { ...(apiError.details ?? {}), scan };
        return rejectedScan(apiError);
      }

      const acceptedRisk = await assessSuspiciousNfcScan(client, context, {
        status: 'accepted',
      });
      let scanLog = await logNfcScan(client, {
        context,
        status: 'accepted',
        reason: validation.reason,
        suspicious: acceptedRisk.suspicious,
        riskScore: acceptedRisk.riskScore,
        riskReasons: acceptedRisk.riskReasons,
      });

      let stampResult;
      try {
        stampResult = await applyStamp({
          client,
          userId: req.user.id,
          merchantId: validation.merchant.id,
          productId: validation.product.id,
          sourceType: 'nfc',
          sourceId: scanLog.id,
          amount: 1,
        });
      } catch (error) {
        const apiError = apiErrorForScan(error);
        const risk = await assessSuspiciousNfcScan(client, context, {
          status: 'rejected',
          extraReasons: ['stamp_failed'],
        });
        scanLog = await markNfcScanRejected(client, {
          scanLogId: scanLog.id,
          reason: apiError.message,
          suspicious: risk.suspicious,
          riskScore: risk.riskScore,
          riskReasons: risk.riskReasons,
        });
        apiError.details = { ...(apiError.details ?? {}), scan: scanLog };
        return rejectedScan(apiError);
      }

      return {
        ok: true,
        data: {
          nfcTag: validation.tag,
          merchant: validation.merchant,
          station: validation.station,
          product: validation.product,
          reward: validation.reward,
          scan: scanLog,
          stamp: stampResult.stamp,
          stampCard: stampResult.card,
        },
      };
    });

    if (!outcome.ok) {
      throw outcome.error;
    }

    res.status(201).json(outcome.data);
  } catch (error) {
    next(error);
  }
});

function rejectedScan(error) {
  return { ok: false, error };
}
