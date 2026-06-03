import { pool } from '../db/pool.js';

const cleanupIntervalMs = 15 * 60 * 1000;

export async function purgeExpiredReceipts(db = pool) {
  const result = await db.query(`
    DELETE FROM receipts
    WHERE expires_at <= now()
  `);

  return result.rowCount ?? 0;
}

export function startReceiptRetentionJob({ db = pool } = {}) {
  let running = false;

  async function runCleanup() {
    if (running) {
      return;
    }

    running = true;
    try {
      const deletedCount = await purgeExpiredReceipts(db);
      if (deletedCount > 0) {
        console.log(`Deleted ${deletedCount} expired receipt(s).`);
      }
    } catch (error) {
      console.error('Failed to delete expired receipts:', error);
    } finally {
      running = false;
    }
  }

  runCleanup();
  const interval = setInterval(runCleanup, cleanupIntervalMs);
  interval.unref?.();

  return () => clearInterval(interval);
}
