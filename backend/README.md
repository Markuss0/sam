# SAM Backend

Node.js + PostgreSQL backend for SAM.

## What Is Included

- Auth with email/password, Google login, and JWT
- Users
- Merchants, merchant locations, and products
- Stamp cards and redeeming
- Receipt storage and receipt item matching
- NFC scan validation with signed tag payloads or rotating codes, replay checks,
  tag status checks, and scan limits
- Postgres schema and seed data

## Setup

Install dependencies:

```powershell
cd C:\sam\backend
npm install
```

Create `.env` if it does not exist:

```powershell
Copy-Item .env.example .env
```

Replace the `JWT_SECRET` placeholder with a long random value before starting the
backend. Keep `.env` local. The database scripts, public demo credentials, and
seed data below are intended only for isolated development, never production.
The scripts expect PostgreSQL 15 in its default Windows installation directory
and initialize the development database with `trust` authentication.

The default `.env` points to the isolated local dev database:

```text
DATABASE_URL=postgresql://sam@localhost:55432/sam_backend
```

For Google login, set:

```text
GOOGLE_CLIENT_IDS=YOUR_WEB_OAUTH_CLIENT_ID.apps.googleusercontent.com
```

`GOOGLE_CLIENT_IDS` is a comma-separated list of Google OAuth client IDs that
the backend accepts as ID-token audiences. For the Flutter app, use the Web OAuth
client ID here and in the app `.env` as `GOOGLE_SERVER_CLIENT_ID`.

Initialize the isolated Postgres database inside `C:\sam\backend\.postgres`:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\init-dev-database.ps1
```

This starts Postgres on port `55432`, creates `sam_backend`, runs the schema migration, and seeds demo data.

To start or stop the dev database later:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\start-dev-database.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\stop-dev-database.ps1
```

Start the backend:

```powershell
npm run dev
```

Health check:

```powershell
curl http://localhost:3000/health
```

## Demo Login

After `npm run db:seed`:

```text
email: demo@sam.local
password: sam-demo-password
```

## Important Endpoints

```text
POST /auth/register
POST /auth/login
POST /auth/google
GET  /auth/me
GET  /users/me
GET  /merchants
GET  /merchants/:idOrSlug/products
GET  /stamp-cards
POST /stamp-cards/:id/redeem
POST /nfc/scan
POST /receipts
```

## NFC Payloads

The current seed script creates demo tags using rotating codes. Example:

```text
sam://stamp?tag=demo-kaffeeplatz-cappuccino&code=demo-code-kaffeeplatz-cappuccino
```

For signed tags, the server expects a nonce and HMAC-SHA256 signature generated
with the server-side tag secret. Use `createSignedToken` in
`src/services/nfcTags.js` to construct the current signature format, which binds
the tag, merchant, station, product, reward and nonce. Its URI includes:

```text
sam://stamp?tag=TAG_UID&nonce=RANDOM_NONCE&sig=SIGNATURE
```

Tag validation follows `token_mode` (`signed` or `rotating`); a bare tag ID or
the early `LOC...%...` prototype payload is not accepted. The server retains
compatibility with the original signed HMAC format. Production requires a
separate tag-provisioning and token-rotation design; public seed codes are only
for testing.

The app should read the NFC payload and send it to:

```http
POST /nfc/scan
Authorization: Bearer <token>
Content-Type: application/json

{
  "payload": "sam://stamp?tag=demo-kaffeeplatz-cappuccino&code=demo-code-kaffeeplatz-cappuccino"
}
```

## Validation

There is currently no `npm test` script. JavaScript syntax can be checked with
`node --check src/app.js`. Run `npm audit --omit=dev` before deployment and review
the [root README](../README.md) for the prototype's security limitations.
