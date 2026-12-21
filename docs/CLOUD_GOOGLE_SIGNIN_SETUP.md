# Google sign-in for the shared Troll Store Cloud

The iOS app's Cloud tab uses Google as its only end-user sign-in provider. VIP and BETA share the same Cloud service and Google-backed account; there is no separate Cloud username/password registration flow in the app.

## Google Cloud configuration

1. Create an OAuth client ID of type **iOS** for bundle ID `com.dophuong3308.trollstore.vip`.
2. Replace `REPLACE_WITH_GOOGLE_IOS_CLIENT_ID.apps.googleusercontent.com` in `TrollStore/CloudGoogleSignIn.swift` with that client ID.
3. In `TrollStore-Info.plist`, replace the placeholder URL scheme with the reversed client ID:
   `com.googleusercontent.apps.CLIENT_ID_PREFIX`.
   The prefix is the client ID with `.apps.googleusercontent.com` removed.
4. On the deployed API server, set `GOOGLE_CLIENT_IDS` to the exact iOS client ID. The backend verifies the ID token's signature, issuer, audience and verified email before issuing its own API session.
5. Rebuild the iOS app and deploy the API over HTTPS.

The Cloud tab also requires the actual HTTPS API base URL. The project repository does not itself provision a server, domain, Google OAuth client, or S3 bucket.

## User experience and account boundaries

- BETA is free forever and works without login or activation.
- The Cloud tab offers **Continue with Google** only. Google handles the account chooser, password entry and any two-step verification.
- VIP and BETA use the same Cloud account when Cloud features are accessed.
- VIP Admin remains a separate privileged area and must retain server-side administrator authentication. Do not make administrator operations available to anonymous users.
- The backend may retain legacy email/password endpoints for administrator or compatibility use, but the normal Cloud UI does not expose them.

## Storage and privacy

Google authentication identifies the user; it does not provide the Cloud storage itself. Files remain in the separately deployed private S3-compatible bucket, and the API enforces the configured per-account quota. The example 100 GiB quota is not a promise of free or provisioned capacity. Provider charges, actual capacity, uptime and backups depend on the deployed infrastructure.

The app receives a short-lived API bearer token after the backend validates the Google ID token. Google passwords are entered only on Google's authentication page and are never collected by the app.
