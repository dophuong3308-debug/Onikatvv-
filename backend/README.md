# Troll Store Cloud API

Node.js 22 API with SQLite metadata and S3-compatible object storage. Production deployment uses Docker Compose, Caddy for automatic public HTTPS, and Cloudflare R2 (or another S3-compatible provider).

## Production architecture

- Caddy listens on public ports 80/443, obtains and renews the TLS certificate, and reverse-proxies requests to the private API container.
- The API container is not published directly to the host.
- SQLite is stored on the persistent Docker volume `troll-store-data`.
- Uploaded objects are gzip-compressed on the API server before being stored in a private S3-compatible bucket. Original file size and compressed object size are tracked separately; the per-user quota counts original bytes. Restore streams the object through gzip decompression and returns the original file name and MIME type. The recommended example is Cloudflare R2.
- Run a single API replica with this SQLite configuration. Back up the database volume separately; object storage is not a backup of SQLite metadata.

## 1. Prepare the server and domain

Use a Linux server with Docker Engine and the Docker Compose plugin. Point the DNS A record for your API hostname (for example, `api.your-domain.example`) to the server's public IPv4 address. If using IPv6, configure an accurate AAAA record too. Allow inbound TCP 80 and 443 and UDP 443 in the server firewall/security group. Caddy requires the hostname to resolve publicly and ports 80/443 to be reachable to obtain and renew public certificates.

## 2. Create the Cloudflare R2 bucket

1. In Cloudflare Dashboard, open **Storage & databases → R2 → Overview** and create a private bucket, for example `troll-store-files`.
2. Create an R2 API token with **Object Read & Write** permission scoped only to this bucket.
3. Record the S3 endpoint shown by Cloudflare: `https://<ACCOUNT_ID>.r2.cloudflarestorage.com`.
4. Record the Access Key ID and Secret Access Key. Keep the secret private; it is shown only when created. Do not put credentials in source control, screenshots, chat, or the iOS app.
5. Use region `auto`. Do not enable public bucket access; the API issues short-lived signed download URLs.

## 3. Configure environment

From this directory:

```sh
cp .env.example .env
```

Edit `.env` on the server only:
- `DOMAIN`: the real API hostname whose DNS points to this server.
- `ACME_EMAIL`: an email address for certificate notifications.
- `PUBLIC_BASE_URL`: `https://` plus the exact API hostname.
- `JWT_SECRET`: generate a unique random value with `openssl rand -hex 32`.
- `ADMIN_EMAIL`: the intended administrator account email.
- `ADMIN_PASSWORD_HASH`: bcrypt hash generated locally; use a long, unique password of at least 14 characters.
- `S3_ENDPOINT`, `S3_BUCKET`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`: values from the R2 setup above.
- `USER_STORAGE_QUOTA_BYTES`: defaults to 99999000000 bytes (99.999 decimal GB) per account. This is an application quota, not storage purchased or allocated by the provider. Provider capacity, billing, and limits remain separate.

Generate the admin hash without placing the password in shell history:

```sh
cd backend
read -s -p "Admin password: " ADMIN_PASSWORD; echo
export ADMIN_PASSWORD
npm ci
npm run admin-hash
unset ADMIN_PASSWORD
```

Copy the printed bcrypt hash into `.env` as `ADMIN_PASSWORD_HASH`. Keep `.env` private; it is excluded from version control.

For password recovery, configure an SMTP account and set `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASS`, and `SMTP_FROM`. Set `PASSWORD_RESET_URL` to an HTTPS page that can accept the `token` query parameter and display it for entry in the app. Reset links expire after 30 minutes and are single-use. SMTP credentials must remain on the server and must never be committed to GitHub.

## 4. Start and verify

From the `backend` directory, after DNS, firewall, `.env`, and bucket setup are complete:

```sh
docker compose config
docker compose up -d --build
docker compose ps
docker compose logs --tail=100 caddy troll-store-api
curl --fail https://YOUR_REAL_API_HOSTNAME/health
```

Expected health response includes `"ok":true`. Replace the curl hostname with the exact value of `DOMAIN`. Check that HTTP redirects to HTTPS and that the certificate is trusted by a normal client. A successful container start alone does not prove S3 credentials or object uploads work; test account registration/login, upload, list, download, and delete with a non-sensitive test file.

## 5. Connect the iOS app

Set the app's API base URL to the deployed `PUBLIC_BASE_URL` (including `https://`, with no trailing slash if the client expects that format), rebuild the iOS app, and verify auth and Cloud operations against the live service. Do not ship S3 credentials or admin secrets in the app.

## Security and capacity model

- Passwords are hashed with bcrypt (cost 12); API tokens are signed JWTs with a 12-hour expiry.
- Admin credentials are provisioned only through environment variables. No default admin password is embedded.
- Rate limits, Helmet headers, owner-scoped file queries, upload size limits, and per-account quota enforcement are enabled.
- Each account has a default logical quota of 99,999,000,000 bytes (99.999 decimal GB). Upload quota is counted using the original file size, not the compressed object size. This is not a purchased or provisioned storage allocation.
- Actual storage capacity, availability, retention, backups, and cost depend on the server and S3 provider/account.
- The SQLite Docker volume must be backed up separately. Protect the server, `.env`, Docker host, and provider account.
- This deployment has not been performed until a real server, domain, DNS, firewall, R2 bucket, and credentials are configured.

## API

- `GET /health`
- `POST /api/auth/register` JSON `{email,password}` (password 12–128 chars)
- `POST /api/auth/login` JSON `{email,password}`
- `POST /api/auth/password-reset/request` JSON `{email}` (requires SMTP configuration; generic response prevents account enumeration)
- `POST /api/auth/password-reset/confirm` JSON `{token,password}` (12–128 character password; one-time 30-minute token)
- `POST /api/auth/google` JSON `{idToken}` (verified Google ID token; set `GOOGLE_CLIENT_IDS`)
- `POST /api/auth/apple` JSON `{idToken}` (verified Apple identity token; set `APPLE_CLIENT_IDS`)

Google and Apple endpoints verify signed provider tokens server-side. Only verified provider emails are accepted. An existing password account is not silently linked to a social identity; the user must first authenticate using its existing method. The iOS client must obtain ID tokens using the official Google Sign-In and AuthenticationServices SDKs and send them to these endpoints.
- `GET /api/me` Bearer token
- `GET /api/admin/overview` admin Bearer token
- `POST /api/admin/licenses` admin Bearer token, JSON `{durationDays}` (1–3650); returns the raw code once
- `GET /api/admin/licenses` admin Bearer token (metadata only)
- `POST /api/vip/activate` user Bearer token, JSON `{code}` (one account per code)
- `GET /api/vip/status` user Bearer token
- `GET /api/cloud/files` Bearer token
- `POST /api/cloud/upload` multipart field `file`, Bearer token
- `GET /api/cloud/files/:id/download` Bearer token (returns a short-lived signed URL to the stored object; compressed backups remain gzip data) 
- `GET /api/cloud/files/:id/restore` Bearer token (streams the original, transparently decompressed file)
- `DELETE /api/cloud/files/:id` Bearer token

The API does not expose admin registration. Admin role is assigned only to the configured `ADMIN_EMAIL` at startup.

## Optional in-app AI chat

The authenticated endpoint `POST /api/ai/chat` proxies chat requests to an OpenAI-compatible chat-completions provider. Configure `AI_API_KEY`, `AI_MODEL`, and (optionally) `AI_API_BASE_URL` in the server environment. The provider key must remain on the server and must never be embedded in the iOS app or committed to Git. The endpoint requires a valid app bearer token, limits requests, bounds message count/size, and requires an HTTPS provider URL (HTTP is allowed only for localhost development). If the variables are not configured, it returns HTTP 503 rather than pretending that online AI is available.
