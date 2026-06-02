import { env } from './config/env.js';
import { pool } from './db/pool.js';
import { createApp } from './app.js';

const app = createApp();

const server = app.listen(env.PORT, () => {
  console.log(`SAM backend listening on http://localhost:${env.PORT}`);
});

async function shutdown() {
  console.log('Shutting down SAM backend...');
  server.close(async () => {
    await pool.end();
    process.exit(0);
  });
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
