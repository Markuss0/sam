# SAM Backend

Node.js + PostgreSQL backend for SAM.

## What Is Included

- Auth with email/password, Google login, and JWT
- Users
- Merchants, merchant locations, and products
- Stamp cards and redeeming
- Receipt storage and receipt item matching
- NFC scan validation with:
  - secure signed tag payloads
  - temporary legacy `%` payload fallback for early testing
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

Temporary demo tag payload:

```text
sam://stamp?tag=demo-kaffeeplatz-cappuccino&nonce=123
```

Legacy fallback payload:

```text
LOCkaffeeplatz%Cappuccino
```

For production, set `signature_required = true` on `nfc_tags` and write tags like:

```text
sam://stamp?tag=TAG_UID&nonce=RANDOM_NONCE&sig=HMAC_SHA256(TAG_UID.NONCE)
```

The app should read the NFC payload and send it to:

```http
POST /nfc/scan
Authorization: Bearer <token>
Content-Type: application/json

{
  "payload": "sam://stamp?tag=demo-kaffeeplatz-cappuccino&nonce=123"
}
```
