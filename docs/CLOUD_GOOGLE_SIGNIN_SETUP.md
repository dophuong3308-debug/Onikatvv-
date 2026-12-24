# Google sign-in and Cloud integration status

## Current repository state

The current iOS **Cloud** tab in `TrollStore/MainTabView.swift` is a local on-device file store. It imports and lists files in the app's local documents area; it does not currently call the remote Cloud API or require Google sign-in.

The repository contains:
- A backend API with Google ID-token verification at `POST /api/auth/google`.
- A preparatory iOS OAuth implementation in `TrollStore/CloudGoogleSignIn.swift`.
- A separate Google OAuth flow for YouTube Analytics in `TrollStore/MediaAndYouTube.swift`.

The Cloud sign-in class is not yet wired into the Cloud tab. The Google client ID and URL scheme are placeholders. Therefore, Google sign-in and remote Cloud storage must **not** be described as active in the current IPA.

## Required setup before enabling remote Cloud

1. Create an OAuth client ID of type **iOS** for bundle ID `com.dophuong3308.trollstore.vip`.
2. Replace the placeholder iOS client ID in `TrollStore/CloudGoogleSignIn.swift` and `TrollStore/MediaAndYouTube.swift`.
3. Replace the placeholder URL scheme in `TrollStore-Info.plist` with `com.googleusercontent.apps.CLIENT_ID_PREFIX`, where the prefix is the client ID without `.apps.googleusercontent.com`.
4. Set `GOOGLE_CLIENT_IDS` on the API server to the exact accepted client ID.
5. Configure the app's HTTPS API base URL and deploy the API with a real domain, persistent database, and private S3-compatible bucket.
6. Wire `CloudGoogleSignIn.signIn()` to the Cloud UI, exchange the returned ID token using `RemoteAPI.signInWithProvider(base:provider:idToken:)`, and replace local-only Cloud actions with authenticated API operations.
7. Build and test sign-in, upload, list, download, restore, and delete on a real device before announcing remote Cloud as available.

Do not put OAuth client secrets, JWT secrets, S3 credentials, or administrator passwords in the iOS app or repository.

## Capacity and privacy

Google authentication identifies the account; it does not provide storage. The configured quota is only an application-side limit. Actual storage capacity, uptime, backups, and costs depend on infrastructure that must be separately provisioned. The displayed local quota in the current Cloud tab is not remote storage.
