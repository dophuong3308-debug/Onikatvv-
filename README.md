# Troll Store ( VIP PRO IPA , TIPA , TAR OR ZIP )

## App icon

![Troll Store app icon](https://raw.githubusercontent.com/dophuong3308-debug/Onikatvv-/main/TrollStore/AppIconSource.jpg)

> Ảnh trên là biểu tượng nguồn của ứng dụng, không phải ảnh chụp màn hình giao diện đang chạy.

**Latest public iOS release:** [Build 167 – unsigned IPA](https://github.com/dophuong3308-debug/Onikatvv-/releases/tag/build-167)


SwiftUI iOS 16+ app generated with XcodeGen. Six tabs: Thư viện, BETA, VIP Admin, Cloud, Project, and iOS 28 Ảo.

## Implemented in the source

- **Thư viện:** local import, list, search, share and delete for IPA/TIPA/ZIP/TAR/GZ files.
- **Video playback:** saved videos play with audio, elapsed/total time, a seek bar, 10-second rewind/forward, play/pause and mute controls.
- **VIP Admin:** server-authenticated admin login, overview metrics and one-time VIP license issuance with configurable expiry.
- **BETA:** free forever, with no sign-in, activation code, subscription, or expiry.
- **VIP Admin:** remains protected by server-side administrator authentication; this is separate from normal BETA and Cloud use.
- **Cloud:** Google-only sign-in (one shared Cloud account for VIP and BETA), Keychain token storage, 100 GiB per-account quota, upload/list/download/delete using private S3-compatible object storage.
- **Project:** project and implementation status.

The regular BETA feature area is still a placeholder. IPA installation directly inside the app is not implemented.

## Backend deployment

The Node.js 22 API is in `backend/`. It uses SQLite, bcrypt password hashing, 12-hour JWTs, rate limits, server-side admin authorization, one-account VIP licenses, and S3-compatible object storage.

1. Provision an S3-compatible bucket and bucket-scoped credentials (for example, Cloudflare R2 or MinIO).
2. Copy `backend/.env.example` to `backend/.env`.
3. Set `JWT_SECRET` to at least 32 random characters, configure `ADMIN_EMAIL`, S3 endpoint/bucket/region/credentials, and the public HTTPS API URL. Generate the admin hash as below and put it in `ADMIN_PASSWORD_HASH`. Because bcrypt hashes contain dollar signs, put the hash in single quotes in `.env`.
4. From the `backend/` directory, install dependencies and generate the hash using a hidden password prompt:
   ```sh
   npm install
   read -s -p 'Admin password: ' ADMIN_PASSWORD
   echo
   export ADMIN_PASSWORD
   npm run admin-hash
   unset ADMIN_PASSWORD
   ```
   Copy the printed hash into `ADMIN_PASSWORD_HASH` in `.env`; keep the password and hash private.
5. Run `docker compose up -d --build` from `backend/` and put the API behind HTTPS.
6. Configure the Google iOS OAuth Client ID and reversed URL scheme in `TrollStore/CloudGoogleSignIn.swift` and `TrollStore-Info.plist`; set the same accepted client ID in `GOOGLE_CLIENT_IDS` on the API server. Then enter the deployed HTTPS API URL in the app's Cloud tab and choose **Continue with Google**. Use the separately provisioned administrator account only in VIP Admin.

The default per-account quota is **100 GiB (107,374,182,400 bytes)**. This is a server-enforced quota, not free or pre-purchased storage. Actual capacity, availability, retention, backup and cost depend on the selected S3 provider and its plan. Configure independent backups and provider-side lifecycle/versioning. The project does not provision or pay for the storage bucket.

See [backend/README.md](backend/README.md) for API routes and deployment details.

## App identity and source attribution

The iOS app declares version **1.0.0 (build 104)** in its bundle metadata. In the Project tab, users can open the canonical GitHub repository, public release page, and commit history:
- Source repository: https://github.com/dophuong3308-debug/Onikatvv-
- Public releases: https://github.com/dophuong3308-debug/Onikatvv-/releases/latest
- Change history: https://github.com/dophuong3308-debug/Onikatvv-/commits/main/

These links identify the source project; they are not an Apple signing certificate or a guarantee that an IPA is signed or trusted by iOS.

## Public downloads

![Troll Store app icon](https://raw.githubusercontent.com/dophuong3308-debug/Onikatvv-/main/TrollStore/AppIconSource.jpg)

**Troll Store — iOS IPA (unsigned)**  
[Open direct IPA download / latest release](https://github.com/dophuong3308-debug/Onikatvv-/releases/latest)

Import the IPA into a signing app such as ESign and sign it with your own valid certificate and provisioning profile before installation.
- **Android APK:** Android source and build workflow are present, but no verified current Android release is available from this iOS build. Check the [public releases page](https://github.com/dophuong3308-debug/Onikatvv-/releases) for separately published Android packages.

## Build and download

The **Build Troll Store IPA and source packages** GitHub Actions workflow builds the unsigned IPA, source ZIP and combined package. Open the repository's Actions tab, select the latest successful run, and download the artifacts.

The IPA is unsigned. It must be signed with a valid certificate and provisioning profile before installation.

## Optional signed IPA workflow

The separate **Build signed Troll Store IPA** workflow is manual. Configure these repository Actions secrets first:

- `IOS_CERTIFICATE_P12_BASE64`: base64-encoded Apple Distribution P12.
- `IOS_CERTIFICATE_PASSWORD`: P12 password.
- `IOS_PROVISIONING_PROFILE_BASE64`: base64-encoded Ad Hoc provisioning profile matching this app's bundle ID.
- `IOS_TEAM_ID`: 10-character Apple Developer Team ID.

Add them in GitHub Settings → Secrets and variables → Actions. Never commit certificates, profiles, passwords or private keys, and do not paste them into chat. After configuring valid assets, run **Build signed Troll Store IPA** manually. It validates the Team ID and bundle ID, signs the app, verifies the signature, and uploads a signed IPA. No signed IPA can be produced until valid Apple signing assets are configured.

## Security notes

- The iOS client requires HTTPS except for localhost development.
- There is no embedded/default admin password. Admin identity is configured on the server.
- Cloud sign-in uses a Google ID token verified by the backend; the app does not collect Google passwords. API bearer tokens are stored in the iOS Keychain and expire after 12 hours.
- BETA is a free local feature area and does not require a Cloud account. VIP Admin remains separately protected.
- Cloud objects are private; download links expire after 120 seconds.
- Do not expose the S3 secret key, database, Docker data volume or `.env` file.

## Verification boundaries

Backend CI checks JavaScript syntax and exercises health, registration/login, admin authorization, VIP license issuance/activation, single-account binding and Cloud metadata endpoints. The iOS workflow separately builds and validates the IPA and ZIP packages.

A live Cloud deployment still requires an actual API host and S3 bucket. A signed IPA still requires valid Apple signing assets. Real S3 transfer and on-device installation must be tested against the configured provider/device; they are not claimed as completed by source-code CI alone.

## ChatGPT Web ảo và AI Hub

The iOS 28 Virtual home screen includes an **AI Hub** app with embedded ChatGPT and Gemini web experiences, provider switching, native settings, a local private file vault, file import/share/delete, and saved display preferences (30/60/120/360/670 FPS target selector, motion/scroll feel, compact layout, and reasoning-profile preference).

- ChatGPT and Gemini run as their official web experiences inside WKWebView; sign-in, model access, image/file features, and usage limits remain governed by each provider's account and service.
- The FPS selector is a target/preference only. Actual frame rate is constrained by the device display, iOS, WebKit, and the loaded page. 360/670 FPS are not guaranteed.
- The reasoning-profile selector stores a UI preference; it cannot force an IQ score or change the provider's model capabilities.
- The AI file vault currently stores imported files locally in the app sandbox. It is not yet synchronized to Cloud storage.
- No AI provider API proxy, web-search/research orchestration, or unlimited Plus entitlement is claimed as implemented. These require provider API credentials, backend endpoints, usage controls, and a deployed service.

## Thư viện đa phương tiện và YouTube

- Thư viện hỗ trợ chọn và lưu nhiều ảnh/video từ Photos; video có thể phát trong ứng dụng với âm thanh, thanh tua, hiển thị thời lượng, tua lùi/tiến 10 giây, phát/tạm dừng và tắt/bật tiếng.
- Có thể nhập nhiều tệp âm thanh từ Files để phát nhạc cục bộ.
- YouTube Analytics dùng Google OAuth và yêu cầu cấu hình iOS Client ID trước khi đăng nhập. Xem [hướng dẫn cấu hình](docs/YOUTUBE_ANALYTICS_SETUP.md).
