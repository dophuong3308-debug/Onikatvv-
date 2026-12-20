# Troll Store ( VIP PRO IPA , TIPA , TAR OR ZIP )

A SwiftUI iOS 16+ project generated with XcodeGen. The app combines five areas: Thư viện, BETA, VIP Admin, Cloud, and Project.

## Current app features

- **Thư viện:** imports supported IPA/TIPA/ZIP/TAR/GZ files into local Documents storage, lists, searches, shares, and deletes them.
- **VIP Admin:** signs in against the backend, displays server-side admin metrics, and issues one-account VIP codes with configurable expiry. Raw codes are shown only once; the server stores only SHA-256 hashes.
- **BETA / VIP:** lets a signed-in user activate a VIP code and check the entitlement status.
- **Cloud:** account registration/login, Keychain token storage, quota display, upload/list/download/delete against an S3-compatible backend. Upload staging is file-based rather than loading the entire file into app memory.
- **BETA:** currently a placeholder for future beta features.
- **Project:** project information and feature status.

## Backend deployment — required for real Cloud and VIP Admin

The backend is in `backend/`. It uses Node.js 22, SQLite for account/file metadata, bcrypt password hashing, short-lived JWTs, rate limits, owner-scoped file access, and S3-compatible object storage.

1. Provision an S3-compatible bucket (for example Cloudflare R2 or MinIO) and a bucket-scoped access key.
2. Copy `backend/.env.example` to `backend/.env`. Set a random 32+ character `JWT_SECRET`, admin email, bcrypt hash (put the hash in single quotes in `.env` because it contains `# Troll Store ( VIP PRO IPA , TIPA , TAR OR ZIP )

A SwiftUI iOS 16+ project generated with XcodeGen. The app combines five areas: Thư viện, BETA, VIP Admin, Cloud, and Project.

## Current app features

- **Thư viện:** imports supported IPA/TIPA/ZIP/TAR/GZ files into local Documents storage, lists, searches, shares, and deletes them.
- **VIP Admin:** signs in against the backend and displays server-side admin overview data. Admin role is enforced by the API, not by a client-side switch.
- **Cloud:** account registration/login, Keychain token storage, quota display, upload/list/download/delete against an S3-compatible backend. Upload staging is file-based rather than loading the entire file into app memory.
- **BETA:** currently a placeholder for future beta features.
- **Project:** project information and feature status.

## Backend deployment — required for real Cloud and VIP Admin

The backend is in `backend/`. It uses Node.js 22, SQLite for account/file metadata, bcrypt password hashing, short-lived JWTs, rate limits, owner-scoped file access, and S3-compatible object storage.

1. Provision an S3-compatible bucket (for example Cloudflare R2 or MinIO) and a bucket-scoped access key.
2. Copy `backend/.env.example` to `backend/.env`. ), S3 endpoint/bucket/region/credentials, and the public HTTPS API URL.
3. Generate an admin password hash locally with `cd backend && npm install && read -s -p 'Admin password: ' ADMIN_PASSWORD; echo; export ADMIN_PASSWORD; npm run admin-hash; unset ADMIN_PASSWORD`. Keep the password and hash private.
4. Deploy with `docker compose up -d --build` from `backend/`, behind an HTTPS reverse proxy.
5. Set the app's Cloud API address to the deployed HTTPS URL. Create a normal account in the app; sign in to VIP Admin with the provisioned admin account.

The default per-user quota is **100 GiB (107,374,182,400 bytes)**. This is an enforced account quota, not free or pre-purchased capacity. Actual available storage, backup, retention, availability, and cost depend on the S3 provider and bucket plan. The backend does not create or pay for a storage account. Configure provider-side lifecycle/versioning and independent backups before storing important data.

API routes include `POST /api/admin/licenses`, `GET /api/admin/licenses`, `POST /api/vip/activate`, and `GET /api/vip/status`, in addition to the account and Cloud endpoints. Deployment details: [backend/README.md](backend/README.md).

## IPA build and signing

### Unsigned IPA

GitHub Actions workflow **Build Troll Store IPA and source packages** builds and validates an unsigned IPA and exports the source ZIP and combined ZIP. Open Actions, choose the latest successful run, then download its artifacts.

### Optional signed IPA

The separate **Build signed Troll Store IPA** workflow is manual and requires these repository Actions secrets:

- `IOS_CERTIFICATE_P12_BASE64`: base64-encoded Apple Distribution P12.
- `IOS_CERTIFICATE_PASSWORD`: password for that P12.
- `IOS_PROVISIONING_PROFILE_BASE64`: base64-encoded Ad Hoc provisioning profile matching the app bundle ID.
- `IOS_TEAM_ID`: 10-character Apple Developer Team ID.

Add them under GitHub repository Settings → Secrets and variables → Actions. Do not commit certificates, profiles, passwords, or private keys and do not paste them into chat. Run the signed workflow manually after the secrets are configured. The workflow checks the team and bundle identifier, signs, verifies the app signature, and uploads a signed IPA artifact. The workflow cannot produce a signed IPA until valid Apple signing assets are supplied.

## Security notes

- API requires HTTPS except localhost development.
- Admin account is provisioned through server environment variables; there is no default password.
- User passwords are bcrypt-hashed; bearer tokens are kept in the iOS Keychain and expire after 12 hours.
- Storage objects are private; downloads use short-lived signed URLs.
- Never expose the S3 secret key, database, Docker data directory, or server environment file publicly.

## Verification status

The source changes and CI checks must pass before calling this release build verified. Backend deployment, a real S3 bucket, Apple signing secrets, and an actual signed device installation are external prerequisites and are not claimed as completed by a source-code commit.
