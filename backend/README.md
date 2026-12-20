# Troll Store Cloud API

Node.js 22 API with SQLite metadata and S3-compatible object storage (Cloudflare R2, MinIO, or another S3-compatible service).

## Security and capacity model

- Passwords are hashed with bcrypt (cost 12); API tokens are signed JWTs with a 12-hour expiry.
- Admin credentials are provisioned only through environment variables. No default admin password is embedded.
- Rate limits, Helmet headers, owner-scoped file queries, upload size limits, and per-account quota enforcement are enabled.
- Each account has a configurable quota; the default is 107,374,182,400 bytes (100 GiB). This is a quota, not a purchased or provisioned storage allocation.
- Actual storage capacity, availability, retention, backups, and cost depend on the S3 bucket/provider and its account limits.
- Put the API behind HTTPS. Do not expose SQLite, S3 credentials, or the Docker data directory publicly.

## Deploy

1. Provision an S3-compatible bucket and access key with access limited to that bucket.
2. Copy `.env.example` to `.env`; set a random JWT_SECRET (32+ characters), admin email, bcrypt password hash, S3 endpoint, bucket, region, and credentials.
3. Generate an admin password hash locally: `npm install` then `read -s -p 'Admin password: ' ADMIN_PASSWORD; echo; export ADMIN_PASSWORD; npm run admin-hash; unset ADMIN_PASSWORD`. Keep the password and hash private.
4. Run `docker compose up -d --build`.
5. Configure HTTPS reverse proxy and set APP_ORIGIN to the app's allowed origin where applicable.
6. Test `GET /health`, register/login, upload, list, download, and delete.

## API

- `POST /api/auth/register` JSON `{email,password}` (password 12–128 chars)
- `POST /api/auth/login` JSON `{email,password}`
- `GET /api/me` Bearer token
- `GET /api/admin/overview` admin Bearer token
- `POST /api/admin/licenses` admin Bearer token, JSON `{durationDays}` (1–3650); returns the raw code once
- `GET /api/admin/licenses` admin Bearer token (metadata only; never returns raw codes)
- `POST /api/vip/activate` user Bearer token, JSON `{code}` (one account per code)
- `GET /api/vip/status` user Bearer token
- `GET /api/cloud/files` Bearer token
- `POST /api/cloud/upload` multipart field `file`, Bearer token
- `GET /api/cloud/files/:id/download` Bearer token (returns a 120-second signed URL)
- `DELETE /api/cloud/files/:id` Bearer token

The API does not expose admin registration. Admin role is assigned only to the configured ADMIN_EMAIL at startup.
